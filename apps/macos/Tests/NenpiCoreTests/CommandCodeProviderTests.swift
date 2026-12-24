import Foundation
import Testing
@testable import NenpiCore

final class RequestLog: @unchecked Sendable {
  private let lock = NSLock()
  private var storage: [URLRequest] = []

  func append(_ request: URLRequest) {
    lock.lock(); defer { lock.unlock() }
    storage.append(request)
  }

  var requests: [URLRequest] {
    lock.lock(); defer { lock.unlock() }
    return storage
  }
}

final class OverlapTracker: @unchecked Sendable {
  private let lock = NSLock()
  private var inFlight: Set<String> = []
  private(set) var overlap = false

  func begin(_ key: String) -> Bool {
    lock.lock(); defer { lock.unlock() }
    inFlight.insert(key)
    if inFlight.count == 2 { overlap = true }
    return inFlight.count == 2
  }

  func bothStarted() -> Bool {
    lock.lock(); defer { lock.unlock() }
    return inFlight.count == 2
  }

  func end(_ key: String) {
    lock.lock(); defer { lock.unlock() }
    inFlight.remove(key)
  }
}

struct CommandCodeProviderTests {
  private let now = Date(timeIntervalSince1970: 1_798_000_000)
  private func fixture(_ name: String) -> Data {
    try! Data(contentsOf: TestPaths.fixturesDirectory.appendingPathComponent("\(name).json"))
  }

  private func makeClient(
    whoami: (Int, Data)? = nil,
    credits: (Int, Data)? = nil,
    subscriptions: (Int, Data)? = nil,
    summary: (Int, Data)? = nil
  ) -> (StubHTTPClient, RequestLog) {
    let log = RequestLog()
    let whoamiBody = whoami ?? (200, fixture("commandcode_whoami"))
    let creditsBody = credits ?? (200, fixture("commandcode_credits"))
    let subscriptionsBody = subscriptions ?? (200, fixture("commandcode_subscriptions"))
    let summaryBody = summary ?? (200, Data(#"{"totalMonthlyCredits":44.1937833337,"totalCost":44.1937833337}"#.utf8))
    let client = StubHTTPClient { request in
      log.append(request)
      let path = request.url?.path ?? ""
      let (status, data): (Int, Data)
      if path.hasSuffix("/v1/whoami") {
        data = whoamiBody.1; status = whoamiBody.0
      } else if path.hasSuffix("/v1/billing/credits") {
        data = creditsBody.1; status = creditsBody.0
      } else if path.hasSuffix("/v1/usage/summary") {
        data = summaryBody.1; status = summaryBody.0
      } else {
        data = subscriptionsBody.1; status = subscriptionsBody.0
      }
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (data, response)
    }
    return (client, log)
  }

  @Test func fetchesAccountPlanAndCredits() async throws {
    let (client, log) = makeClient()
    let provider = CommandCodeProvider(client: client)
    let snapshot = try await provider.fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    #expect(snapshot.provider == .commandCode)
    #expect(snapshot.planName == "GOAT")
    #expect(snapshot.accountName == "mojoaar")
    #expect(snapshot.windows.map(\.id) == [.fiveHour, .weekly, .monthly])
    #expect(snapshot.windows[2].resetAt == ISO8601DateFormatter().date(from: "2027-01-23T10:30:45Z"))
    if case .money(_, let cap, _) = snapshot.windows[2].value {
      #expect(cap == Money(amount: 100, currency: "USD"))
    } else {
      Issue.record("expected monthly money window")
    }
    #expect(snapshot.windows[0].isLimited)
    #expect(log.requests.count == 4)
    for request in log.requests {
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
    }
  }

  @Test func fetchesCreditsAndSubscriptionsConcurrently() async throws {
    let tracker = OverlapTracker()
    let whoamiData = fixture("commandcode_whoami")
    let creditsData = fixture("commandcode_credits")
    let subscriptionsData = fixture("commandcode_subscriptions")
    let client = StubHTTPClient { request in
      let path = request.url?.path ?? ""
      let status = 200
      let data: Data
      if path.hasSuffix("/v1/whoami") {
        data = whoamiData
      } else if path.hasSuffix("/v1/usage/summary") {
        data = Data("{}".utf8)
      } else {
        let key = path.hasSuffix("/billing/credits") ? "credits" : "subscriptions"
        let together = tracker.begin(key)
        if !together {
          for _ in 0..<200 {
            if tracker.bothStarted() { break }
            try? await Task.sleep(nanoseconds: 1_000_000)
          }
        }
        tracker.end(key)
        data = key == "credits" ? creditsData : subscriptionsData
      }
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (data, response)
    }
    let provider = CommandCodeProvider(client: client)
    _ = try await provider.fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    #expect(tracker.overlap)
  }

  @Test func orgAccountAddsOrgIDQuery() async throws {
    let whoami = Data(#"{"success":true,"user":{"id":"user_test","name":"Test User","email":"test@example.com","userName":"mojoaar"},"org":{"id":"org_123","name":"Acme"}}"#.utf8)
    let (client, log) = makeClient(whoami: (200, whoami))
    let provider = CommandCodeProvider(client: client)
    _ = try await provider.fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    let requests = log.requests
    let whoamiRequest = requests.first { $0.url?.path.hasSuffix("/v1/whoami") == true }!
    let creditsRequest = requests.first { $0.url?.path.hasSuffix("/v1/billing/credits") == true }!
    let subsRequest = requests.first { $0.url?.path.hasSuffix("/v1/billing/subscriptions") == true }!
    let summaryRequest = requests.first { $0.url?.path.hasSuffix("/v1/usage/summary") == true }!
    #expect(whoamiRequest.url?.query?.contains("orgId") != true)
    #expect(URLComponents(url: creditsRequest.url!, resolvingAgainstBaseURL: false)?.queryItems?.contains(URLQueryItem(name: "orgId", value: "org_123")) == true)
    #expect(URLComponents(url: subsRequest.url!, resolvingAgainstBaseURL: false)?.queryItems?.contains(URLQueryItem(name: "orgId", value: "org_123")) == true)
    #expect(URLComponents(url: summaryRequest.url!, resolvingAgainstBaseURL: false)?.queryItems?.contains(URLQueryItem(name: "orgId", value: "org_123")) == true)
  }

  @Test func optionalMetadataFailureDoesNotBreakCredits() async throws {
    let (client, _) = makeClient(whoami: (500, Data()), subscriptions: (500, Data()), summary: (500, Data()))
    let provider = CommandCodeProvider(client: client)
    let snapshot = try await provider.fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    #expect(snapshot.planName == nil)
    #expect(snapshot.accountName == nil)
    #expect(snapshot.windows.last?.value == .remainingCredits(Money(amount: Decimal(string: "55.8062166663")!, currency: "USD")))
    #expect(snapshot.windows.last?.resetAt == nil)
  }

  @Test func subscriptionPeriodEndWithoutFractionalSeconds() async throws {
    let body = String(decoding: fixture("commandcode_subscriptions"), as: UTF8.self)
      .replacingOccurrences(of: "2027-01-23T10:30:45.000Z", with: "2027-01-23T10:30:45Z")
    let (client, _) = makeClient(subscriptions: (200, Data(body.utf8)))
    let snapshot = try await CommandCodeProvider(client: client)
      .fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    #expect(snapshot.windows[2].resetAt == ISO8601DateFormatter().date(from: "2027-01-23T10:30:45Z"))
  }

  @Test func whoamiOrgLimitsMapToSpendLimits() async throws {
    let whoami = Data(#"""
    {
      "success": true,
      "user": { "userName": "mojoaar" },
      "org": null,
      "orgLimits": [
        {
          "scope": "org",
          "limit": 1,
          "spent": 0.01,
          "exceeded": false,
          "resetAt": "2027-01-23T10:30:45Z",
          "resetInterval": "monthly"
        },
        {
          "scope": "model",
          "model": "claude-sonnet-5-6",
          "modelLabel": "Claude Sonnet 5.6",
          "limit": 20,
          "spent": 4,
          "exceeded": false,
          "resetAt": "2027-01-23T10:30:45Z",
          "resetInterval": "daily"
        }
      ]
    }
    """#.utf8)
    let (client, _) = makeClient(whoami: (200, whoami))
    let snap = try await CommandCodeProvider(client: client)
      .fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    let limits = try #require(snap.details?.spendLimits)
    #expect(limits.count == 2)
    #expect(limits[0].scope == "org")
    #expect(limits[0].limit == Money(amount: 1, currency: "USD"))
    #expect(limits[0].spent == Money(amount: Decimal(string: "0.01")!, currency: "USD"))
    #expect(limits[0].resetInterval == "monthly")
    #expect(limits[0].resetAt == ISO8601DateFormatter().date(from: "2027-01-23T10:30:45Z"))
    #expect(limits[1].scope == "model")
    #expect(limits[1].modelLabel == "Claude Sonnet 5.6")
    #expect(limits[1].limit == Money(amount: 20, currency: "USD"))
  }

  @Test func summaryDerivesMonthlyPoolForGoat() async throws {
    let credits = Data(#"{"credits":{"monthlyCredits":42.0629980343,"purchasedCredits":0,"freeCredits":0},"windowLimits":{"fiveHour":{"used":8.0592411947,"cap":14,"exceeded":false,"resetAt":0},"weekly":{"used":27.9370019657,"cap":35,"exceeded":false,"resetAt":0}}}"#.utf8)
    let summary = Data(#"{"totalMonthlyCredits":27.9370019657,"totalCost":27.9370019657,"totalCount":1358}"#.utf8)
    let (client, log) = makeClient(credits: (200, credits), summary: (200, summary))
    let snapshot = try await CommandCodeProvider(client: client)
      .fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    let monthly = try #require(snapshot.windows.first(where: { $0.id == .monthly }))
    #expect(monthly.value == .money(
      used: Money(amount: Decimal(string: "27.9370019657")!, currency: "USD"),
      cap: Money(amount: 70, currency: "USD"),
      remaining: Money(amount: Decimal(string: "42.0629980343")!, currency: "USD")
    ))
    #expect(abs((monthly.fraction ?? 0) - 0.3991) < 0.001)
    let request = try #require(log.requests.first(where: { $0.url?.path.hasSuffix("/v1/usage/summary") == true }))
    #expect(request.url?.path == "/v1/usage/summary")
  }

  @Test func creditsErrorsThrow() async {
    let cases: [(Int, Data, ProviderError)] = [
      (401, Data(), .unauthorized),
      (403, Data(), .forbidden),
      (500, Data(), .server(500)),
      (200, Data("not json".utf8), .decode)
    ]
    for (status, data, expected) in cases {
      let (client, _) = makeClient(credits: (status, data))
      let provider = CommandCodeProvider(client: client)
      do {
        _ = try await provider.fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
        Issue.record("expected \(expected)")
      } catch {
        #expect(error as? ProviderError == expected)
      }
    }
  }

  @Test func proUsesCatalogUnlessSubscriptionAmountPresent() async throws {
    let proBody = String(decoding: fixture("commandcode_subscriptions"), as: UTF8.self)
      .replacingOccurrences(of: "\"planId\":\"individual-goat\"", with: "\"planId\":\"individual-pro\"")
    let (client, _) = makeClient(subscriptions: (200, Data(proBody.utf8)), summary: (500, Data()))
    let snapshot = try await CommandCodeProvider(client: client)
      .fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    if case .money(_, let cap, _) = snapshot.windows[2].value {
      #expect(cap == Money(amount: 110, currency: "USD"))
    } else {
      Issue.record("expected monthly money window")
    }

    let withAmount = proBody.replacingOccurrences(
      of: "\"planId\":\"individual-pro\",",
      with: "\"planId\":\"individual-pro\",\"monthlyCredits\":80,"
    )
    let (client2, _) = makeClient(subscriptions: (200, Data(withAmount.utf8)))
    let snapshot2 = try await CommandCodeProvider(client: client2)
      .fetch(credentials: ProviderCredentials(apiKey: "tok", orgID: nil), now: now)
    if case .money(_, let cap, let remaining) = snapshot2.windows[2].value {
      #expect(cap == Money(amount: 80, currency: "USD"))
      #expect(remaining == Money(amount: Decimal(string: "55.8062166663")!, currency: "USD"))
    } else {
      Issue.record("expected monthly money window")
    }
  }
}
