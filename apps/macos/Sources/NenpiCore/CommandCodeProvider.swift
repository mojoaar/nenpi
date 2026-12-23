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
      path: "/alpha/billing/credits",
      query: orgQuery(orgID),
      apiKey: credentials.apiKey
    )
    let creditsData = try await client.fetchData(creditsRequest)

    let subscription = await fetchSubscription(apiKey: credentials.apiKey, orgID: orgID)
    return try CommandCodeMapper.snapshot(
      credits: creditsData,
      planID: subscription.planID,
      subscriptionLimit: subscription.monthlyLimit,
      billingResetAt: subscription.periodEnd,
      accountName: metadata.accountName,
      now: now
    )
  }

  private func fetchWhoami(apiKey: String) async -> (accountName: String?, orgID: String?) {
    let request = request(
      path: "/alpha/whoami",
      query: [URLQueryItem(name: "limits", value: "1")],
      apiKey: apiKey
    )
    do {
      let data = try await client.fetchData(request)
      let response = try JSONDecoder().decode(WhoamiResponse.self, from: data)
      let accountName = nonEmpty(response.user?.userName) ?? nonEmpty(response.user?.email)
      return (accountName, nonEmpty(response.org?.id))
    } catch {
      return (nil, nil)
    }
  }

  private func fetchSubscription(
    apiKey: String,
    orgID: String?
  ) async -> (planID: String?, monthlyLimit: Money?, periodEnd: Date?) {
    let request = request(
      path: "/alpha/billing/subscriptions",
      query: orgQuery(orgID),
      apiKey: apiKey
    )
    do {
      let data = try await client.fetchData(request)
      let response = try JSONDecoder().decode(SubscriptionsResponse.self, from: data)
      let planID = nonEmpty(response.data?.planId)
      let limit = response.data?.monthlyCredits.map { Money(amount: $0, currency: "USD") }
      let periodEnd = response.data?.currentPeriodEnd.flatMap(parseISO8601)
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

  private func parseISO8601(_ value: String) -> Date? {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractional.date(from: value) { return date }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: value)
  }

  private struct WhoamiResponse: Decodable {
    let user: User?
    let org: Org?

    struct User: Decodable {
      let userName: String?
      let email: String?
    }

    struct Org: Decodable {
      let id: String?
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
