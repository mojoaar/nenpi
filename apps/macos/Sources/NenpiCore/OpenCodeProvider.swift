import Foundation

struct OpenCodeProvider: UsageProvider {
  let id = ProviderID.openCodeGo
  private let client: any HTTPClient
  private let endpoint: URL
  private let consoleMeEndpoint: URL
  private let budgetsEndpoint: URL

  init(
    client: any HTTPClient,
    endpoint: URL = URL(string: "https://opencode.ai/inference/go/v1/usage")!,
    consoleMeEndpoint: URL = URL(string: "https://opencode.ai/console/api/v2/me")!,
    budgetsEndpoint: URL = URL(string: "https://opencode.ai/console/api/v2/budgets/members")!
  ) {
    self.client = client
    self.endpoint = endpoint
    self.consoleMeEndpoint = consoleMeEndpoint
    self.budgetsEndpoint = budgetsEndpoint
  }

  func fetch(credentials: ProviderCredentials, now: Date) async throws -> ProviderSnapshot {
    async let metadata = fetchConsoleMetadata(apiKey: credentials.apiKey)
    let request = usageRequest(apiKey: credentials.apiKey, orgID: credentials.orgID)
    let response = try await client.fetch(UsageResponse.self, request: request)
    let windows = response.windows(now: now)
    guard !windows.isEmpty else { throw ProviderError.decode }
    let console = await metadata

    return ProviderSnapshot(
      provider: id,
      planName: nil,
      accountName: console.workspaceName,
      windows: windows,
      updatedAt: now,
      details: console.spendLimits.isEmpty ? nil : ProviderDetails(spendLimits: console.spendLimits)
    )
  }

  private func usageRequest(apiKey: String, orgID: String?) -> URLRequest {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "GET"
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    if let orgID {
      request.setValue(orgID, forHTTPHeaderField: "x-opencode-org-id")
    }
    return request
  }

  private func fetchConsoleMetadata(apiKey: String) async -> (workspaceName: String?, spendLimits: [SpendLimit]) {
    var request = URLRequest(url: consoleMeEndpoint)
    request.httpMethod = "GET"
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    guard let me = try? await client.fetch(ConsoleMeResponse.self, request: request) else {
      return (nil, [])
    }
    let workspaceName = nonEmpty(me.workspace?.name)
    guard me.scopes?.contains("budgets:read") == true,
      let memberID = nonEmpty(me.credential?.user?.id) ?? nonEmpty(me.credential?.serviceAccount?.id)
    else {
      return (workspaceName, [])
    }
    var budgetsRequest = URLRequest(url: budgetsEndpoint)
    budgetsRequest.httpMethod = "GET"
    budgetsRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    guard let rows = try? await client.fetch([BudgetMemberResponse].self, request: budgetsRequest) else {
      return (workspaceName, [])
    }
    let limits = rows.compactMap { row -> SpendLimit? in
      guard nonEmpty(row.userId) == memberID,
        let limit = money(fromMicroCents: row.limitMicroCents),
        let spent = money(fromMicroCents: row.spentMicroCents)
      else { return nil }
      return SpendLimit(
        id: "budget:\(memberID)",
        scope: "budget",
        modelLabel: nil,
        limit: limit,
        spent: spent,
        isLimited: row.exceeded ?? false,
        resetAt: row.resetsAt.flatMap { ISO8601Parser.date(from: $0) },
        resetInterval: nil
      )
    }
    return (workspaceName, limits)
  }

  private func money(fromMicroCents raw: String?) -> Money? {
    guard let raw, let value = Decimal(string: raw) else { return nil }
    return Money(amount: value / Decimal(100_000_000), currency: "USD")
  }

  private func nonEmpty(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  private struct ConsoleMeResponse: Decodable {
    let workspace: Workspace?
    let credential: Credential?
    let scopes: [String]?

    struct Workspace: Decodable {
      let name: String?
    }

    struct Credential: Decodable {
      let user: User?
      let serviceAccount: ServiceAccount?

      private enum CodingKeys: String, CodingKey {
        case user, serviceAccount = "service_account"
      }

      struct User: Decodable {
        let id: String?
      }

      struct ServiceAccount: Decodable {
        let id: String?
      }
    }
  }

  private struct BudgetMemberResponse: Decodable {
    let userId: String?
    let limitMicroCents: String?
    let spentMicroCents: String?
    let exceeded: Bool?
    let resetsAt: String?

    private enum CodingKeys: String, CodingKey {
      case userId = "user_id"
      case limitMicroCents = "limit_micro_cents"
      case spentMicroCents = "spent_micro_cents"
      case exceeded
      case resetsAt = "resets_at"
    }
  }

  private struct UsageResponse: Decodable {
    let usage: Usage?

    func windows(now: Date) -> [UsageWindow] {
      guard let usage else { return [] }
      let entries: [(WindowID, Window?)] = [
        (.rolling, usage.rolling),
        (.weekly, usage.weekly),
        (.monthly, usage.monthly)
      ]
      return entries.compactMap { id, window in
        guard let window else { return nil }
        let resetDate = window.resetDate
        let expired = resetDate.map { $0 <= now } ?? false
        return UsageWindow(
          id: id,
          value: .percent(expired ? 0 : window.percent),
          resetAt: expired ? nil : resetDate,
          isLimited: expired ? false : window.isLimited
        )
      }
    }

    struct Usage: Decodable {
      let rolling: Window?
      let weekly: Window?
      let monthly: Window?

      private enum CodingKeys: String, CodingKey {
        case rolling, weekly, monthly
      }

      init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rolling = (try? container.decodeIfPresent(Window.self, forKey: .rolling)) ?? nil
        weekly = (try? container.decodeIfPresent(Window.self, forKey: .weekly)) ?? nil
        monthly = (try? container.decodeIfPresent(Window.self, forKey: .monthly)) ?? nil
      }
    }

    struct Window: Decodable {
      let percent: Double
      let resetDate: Date?
      let isLimited: Bool

      private enum CodingKeys: String, CodingKey {
        case percent, status, limited, resetsAt
      }

      init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        percent = try container.decode(Double.self, forKey: .percent)
        let status = try container.decodeIfPresent(String.self, forKey: .status)
        let limited = try container.decodeIfPresent(Bool.self, forKey: .limited)
        // Live API uses status "ok"/"rate-limited" and ISO resetsAt; keep the older fixture shape readable.
        isLimited = status.map { $0 == "rate-limited" } ?? limited ?? false
        if let text = try? container.decode(String.self, forKey: .resetsAt) {
          resetDate = ISO8601Parser.date(from: text)
        } else if let millis = try? container.decode(Double.self, forKey: .resetsAt),
          millis.isFinite, millis > 0
        {
          resetDate = Date(timeIntervalSince1970: millis / 1000)
        } else {
          resetDate = nil
        }
      }
    }
  }
}
