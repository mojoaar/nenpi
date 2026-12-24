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

    var windows: [UsageWindow] = []
    for info in response.balanceInfos ?? [] {
      guard let currency = info.currency?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
        currency == "USD" || currency == "CNY",
        let rawAmount = info.totalBalance?.trimmingCharacters(in: .whitespacesAndNewlines),
        let amount = Decimal(string: rawAmount)
      else { continue }
      let id: WindowID = currency == "USD" ? .balanceUSD : .balanceCNY
      windows.append(UsageWindow(
        id: id,
        value: .remainingCredits(Money(amount: amount, currency: currency)),
        resetAt: nil,
        isLimited: false
      ))
    }
    windows.sort { lhs, rhs in
      let order: [WindowID: Int] = [.balanceUSD: 0, .balanceCNY: 1]
      return (order[lhs.id] ?? 0) < (order[rhs.id] ?? 0)
    }
    guard !windows.isEmpty else { throw ProviderError.decode }

    return ProviderSnapshot(
      provider: id,
      planName: nil,
      accountName: nil,
      windows: windows,
      updatedAt: now,
      details: ProviderDetails(balanceUnavailable: !response.isAvailable)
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

    private enum CodingKeys: String, CodingKey {
      case currency
      case totalBalance = "total_balance"
    }
  }
}
