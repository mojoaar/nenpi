import Foundation

struct CommandCodeProvider: UsageProvider {
  let id = ProviderID.commandCode
  private let client: any HTTPClient
  private let baseURL: URL

  init(client: any HTTPClient, baseURL: URL = URL(string: "https://api.commandcode.ai")!) {
    self.client = client
    self.baseURL = baseURL
  }

  func fetch(credentials: ProviderCredentials, now: Date) async throws -> ProviderSnapshot {
    let metadata = await fetchWhoami(apiKey: credentials.apiKey)
    let orgID = metadata.orgID ?? credentials.orgID

    let creditsRequest = request(
      path: "/v1/billing/credits",
      query: orgQuery(orgID),
      apiKey: credentials.apiKey
    )
    async let creditsData = client.fetchData(creditsRequest)
    async let subscription = fetchSubscription(apiKey: credentials.apiKey, orgID: orgID)
    async let summary = fetchUsageSummary(apiKey: credentials.apiKey, orgID: orgID)

    let subscriptionData = await subscription
    let summaryData = await summary
    return try await CommandCodeMapper.snapshot(
      credits: creditsData,
      planID: subscriptionData.planID,
      subscriptionLimit: subscriptionData.monthlyLimit,
      billingResetAt: subscriptionData.periodEnd,
      accountName: metadata.accountName,
      now: now,
      orgLimits: metadata.orgLimits,
      orgID: orgID,
      summary: summaryData
    )
  }

  private func fetchUsageSummary(apiKey: String, orgID: String?) async -> CommandCodeUsageSummary? {
    try? await CommandCodeUsageSummaryClient(client: client)
      .fetch(apiKey: apiKey, orgID: orgID, since: nil)
  }

  private func fetchWhoami(apiKey: String) async -> (accountName: String?, orgID: String?, orgLimits: [SpendLimit]) {
    let request = request(
      path: "/v1/whoami",
      query: [URLQueryItem(name: "limits", value: "1")],
      apiKey: apiKey
    )
    do {
      let data = try await client.fetchData(request)
      let response = try JSONDecoder().decode(WhoamiResponse.self, from: data)
      let accountName = nonEmpty(response.user?.userName) ?? nonEmpty(response.user?.email)
      return (accountName, nonEmpty(response.org?.id), spendLimits(from: response.orgLimits ?? []))
    } catch {
      return (nil, nil, [])
    }
  }

  private func spendLimits(from limits: [WhoamiResponse.OrgLimit]) -> [SpendLimit] {
    limits.enumerated().compactMap { index, raw in
      guard let limit = raw.limit, let spent = raw.spent else { return nil }
      let scope = nonEmpty(raw.scope) ?? "org"
      let modelLabel = nonEmpty(raw.modelLabel) ?? nonEmpty(raw.model)
      let resetAt = raw.resetAt.flatMap { ISO8601Parser.date(from: $0) }
      let limitMoney = Money(amount: limit, currency: "USD")
      return SpendLimit(
        id: "\(scope):\(raw.model ?? modelLabel ?? "\(index)")",
        scope: scope,
        modelLabel: modelLabel,
        limit: limitMoney,
        spent: Money(amount: spent, currency: "USD"),
        isLimited: (raw.exceeded ?? false) || limit <= 0,
        resetAt: resetAt,
        resetInterval: nonEmpty(raw.resetInterval)
      )
    }
  }

  private func fetchSubscription(
    apiKey: String,
    orgID: String?
  ) async -> (planID: String?, monthlyLimit: Money?, periodEnd: Date?) {
    let request = request(
      path: "/v1/billing/subscriptions",
      query: orgQuery(orgID),
      apiKey: apiKey
    )
    do {
      let data = try await client.fetchData(request)
      let response = try JSONDecoder().decode(SubscriptionsResponse.self, from: data)
      let planID = nonEmpty(response.data?.planId)
      let limit = response.data?.monthlyCredits.map { Money(amount: $0, currency: "USD") }
      let periodEnd = response.data?.currentPeriodEnd.flatMap(ISO8601Parser.date(from:))
      return (planID, limit, periodEnd)
    } catch {
      return (nil, nil, nil)
    }
  }

  private func orgQuery(_ orgID: String?) -> [URLQueryItem] {
    guard let orgID = nonEmpty(orgID) else { return [] }
    return [URLQueryItem(name: "orgId", value: orgID)]
  }

  private func request(path: String, query: [URLQueryItem], apiKey: String) -> URLRequest {
    var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
    let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
    components.path = basePath + path
    if !query.isEmpty { components.queryItems = query }
    var request = URLRequest(url: components.url!)
    request.httpMethod = "GET"
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    return request
  }

  private func nonEmpty(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  private struct WhoamiResponse: Decodable {
    let user: User?
    let org: Org?
    let orgLimits: [OrgLimit]?

    struct User: Decodable {
      let userName: String?
      let email: String?
    }

    struct Org: Decodable {
      let id: String?
    }

    struct OrgLimit: Decodable {
      let scope: String?
      let model: String?
      let modelLabel: String?
      let limit: Decimal?
      let spent: Decimal?
      let exceeded: Bool?
      let resetAt: String?
      let resetInterval: String?

      private enum CodingKeys: String, CodingKey {
        case scope, model, modelLabel, limit, spent, exceeded, resetAt, resetInterval
      }

      init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        scope = (try? container.decodeIfPresent(String.self, forKey: .scope)) ?? nil
        model = (try? container.decodeIfPresent(String.self, forKey: .model)) ?? nil
        modelLabel = (try? container.decodeIfPresent(String.self, forKey: .modelLabel)) ?? nil
        limit = (try? container.decodeIfPresent(Decimal.self, forKey: .limit)) ?? nil
        spent = (try? container.decodeIfPresent(Decimal.self, forKey: .spent)) ?? nil
        exceeded = (try? container.decodeIfPresent(Bool.self, forKey: .exceeded)) ?? nil
        resetAt = (try? container.decodeIfPresent(String.self, forKey: .resetAt)) ?? nil
        resetInterval = (try? container.decodeIfPresent(String.self, forKey: .resetInterval)) ?? nil
      }
    }
  }

  private struct SubscriptionsResponse: Decodable {
    let data: Subscription?

    struct Subscription: Decodable {
      let planId: String?
      let monthlyCredits: Decimal?
      let currentPeriodEnd: String?
    }
  }
}
