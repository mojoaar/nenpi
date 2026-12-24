import Foundation

struct DeepSeekProvider: UsageProvider {
  let id = ProviderID.deepSeek
  private let client: any HTTPClient
  private let endpoint: URL

  init(client: any HTTPClient, endpoint: URL = URL(string: "https://api.deepseek.com/user/balance")!) {
    self.client = client
    self.endpoint = endpoint
  }

  func fetch(credentials: ProviderCredentials, now: Date) async throws -> ProviderSnapshot {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "GET"
    request.setValue("Bearer \(credentials.apiKey)", forHTTPHeaderField: "Authorization")
    let response = try await client.fetch(BalanceResponse.self, request: request)

    var entries: [(UsageWindow, PrepaidBalanceBreakdown?)] = []
    for info in response.balanceInfos ?? [] {
      guard let currency = info.currency?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
        currency == "USD" || currency == "CNY",
        let rawAmount = info.totalBalance?.trimmingCharacters(in: .whitespacesAndNewlines),
        let amount = Decimal(string: rawAmount)
      else { continue }
      let id: WindowID = currency == "USD" ? .balanceUSD : .balanceCNY
      let window = UsageWindow(
        id: id,
        value: .remainingCredits(Money(amount: amount, currency: currency)),
        resetAt: nil,
        isLimited: false
      )

      var breakdown: PrepaidBalanceBreakdown?
      if let rawGranted = info.grantedBalance?.trimmingCharacters(in: .whitespacesAndNewlines),
        let rawToppedUp = info.toppedUpBalance?.trimmingCharacters(in: .whitespacesAndNewlines),
        let granted = Decimal(string: rawGranted),
        let toppedUp = Decimal(string: rawToppedUp),
        granted >= 0, toppedUp >= 0
      {
        breakdown = PrepaidBalanceBreakdown(
          granted: Money(amount: granted, currency: currency),
          toppedUp: Money(amount: toppedUp, currency: currency)
        )
      }
      entries.append((window, breakdown))
    }
    let order: [WindowID: Int] = [.balanceUSD: 0, .balanceCNY: 1]
    entries.sort { (order[$0.0.id] ?? 0) < (order[$1.0.id] ?? 0) }
    let windows = entries.map(\.0)
    let breakdowns = entries.compactMap(\.1)
    guard !windows.isEmpty else { throw ProviderError.decode }

    return ProviderSnapshot(
      provider: id,
      planName: nil,
      accountName: nil,
      windows: windows,
      updatedAt: now,
      details: ProviderDetails(
        balanceUnavailable: !response.isAvailable,
        balanceBreakdowns: breakdowns
      )
    )
  }

  private struct BalanceResponse: Decodable {
    let isAvailable: Bool
    let balanceInfos: [BalanceInfo]?

    private enum CodingKeys: String, CodingKey {
      case isAvailable = "is_available"
      case balanceInfos = "balance_infos"
    }
  }

  private struct BalanceInfo: Decodable {
    let currency: String?
    let totalBalance: String?
    let grantedBalance: String?
    let toppedUpBalance: String?

    private enum CodingKeys: String, CodingKey {
      case currency
      case totalBalance = "total_balance"
      case grantedBalance = "granted_balance"
      case toppedUpBalance = "topped_up_balance"
    }
  }
}
