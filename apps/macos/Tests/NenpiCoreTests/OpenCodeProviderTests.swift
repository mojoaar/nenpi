import Foundation
import Testing
@testable import NenpiCore

struct OpenCodeProviderTests {
  private let now = Date(timeIntervalSince1970: 1_798_027_200)
  private let endpoint = URL(string: "https://opencode.ai/inference/go/v1/usage")!

  private func fixture() -> Data {
    try! Data(contentsOf: TestPaths.fixturesDirectory.appendingPathComponent("opencode_usage.json"))
  }

  private func makeClient(status: Int = 200, data: Data? = nil) -> (StubHTTPClient, RequestLog) {
    let log = RequestLog()
    let body = data ?? fixture()
    let client = StubHTTPClient { request in
      log.append(request)
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (body, response)
    }
    return (client, log)
  }

  @Test func mapsPercentWindows() async throws {
    let (client, log) = makeClient()
    let provider = OpenCodeProvider(client: client, endpoint: endpoint)
    let snapshot = try await provider.fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)

    #expect(snapshot.provider == .openCodeGo)
    #expect(snapshot.planName == nil)
    #expect(snapshot.accountName == nil)
    #expect(snapshot.windows.map(\.id) == [.rolling, .weekly, .monthly])
    #expect(snapshot.windows.map(\.value) == [.percent(0), .percent(99), .percent(0)])
    #expect(snapshot.windows[1].resetAt == Date(timeIntervalSince1970: 1_798_416_000))
    #expect(snapshot.windows[1].level == .warning)
    #expect(!snapshot.windows[1].isExceeded)

    let request = try #require(log.requests.first(where: { $0.url == endpoint }))
    #expect(request.httpMethod == "GET")
    #expect(request.url == endpoint)
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer key")
    #expect(request.value(forHTTPHeaderField: "x-opencode-org-id") == nil)
  }

  @Test func sendsOrgHeaderAndLimitedFlag() async throws {
    let body = String(decoding: fixture(), as: UTF8.self)
      .replacingOccurrences(of: "\"monthly\":{\"status\":\"ok\",\"percent\":0,\"resetsAt\":\"2027-01-22T12:16:23.000Z\"}", with: "\"monthly\":{\"status\":\"rate-limited\",\"percent\":100,\"resetsAt\":\"2027-01-22T12:16:23.000Z\"}")
    let (client, log) = makeClient(data: Data(body.utf8))
    let provider = OpenCodeProvider(client: client, endpoint: endpoint)
    let snapshot = try await provider.fetch(credentials: ProviderCredentials(apiKey: "key", orgID: "org_123"), now: now)

    let request = try #require(log.requests.first(where: { $0.url == endpoint }))
    #expect(request.value(forHTTPHeaderField: "x-opencode-org-id") == "org_123")
    #expect(snapshot.windows[2].isLimited)
    #expect(snapshot.windows[2].level == .reached)
  }

  @Test func normalizesZeroAndPastResets() async throws {
    let body = Data(#"{"usage":{"rolling":{"status":"rate-limited","percent":100,"resetsAt":0},"weekly":{"status":"rate-limited","percent":100,"resetsAt":1798027200000},"monthly":{"status":"ok","percent":25,"resetsAt":"2027-01-22T12:16:23.000Z"}}}"#.utf8)
    let (client, _) = makeClient(data: body)
    let snapshot = try await OpenCodeProvider(client: client, endpoint: endpoint)
      .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)

    #expect(snapshot.windows[0].resetAt == nil)
    #expect(snapshot.windows[0].value == .percent(100))
    #expect(snapshot.windows[0].isLimited)
    #expect(snapshot.windows[1].resetAt == nil)
    #expect(snapshot.windows[1].value == .percent(0))
    #expect(!snapshot.windows[1].isLimited)
    #expect(snapshot.windows[2].value == .percent(25))
    #expect(snapshot.windows[2].resetAt != nil)
  }

  @Test func malformedWindowIsSkipped() async throws {
    let body = Data(#"{"usage":{"rolling":{"status":"ok","resetsAt":"2026-12-28T00:00:00.000Z"},"weekly":{"status":"ok","percent":99,"resetsAt":"2026-12-28T00:00:00.000Z"},"monthly":{"status":"ok","percent":0,"resetsAt":"2027-01-22T12:16:23.000Z"}}}"#.utf8)
    let (client, _) = makeClient(data: body)
    let snapshot = try await OpenCodeProvider(client: client, endpoint: endpoint)
      .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
    #expect(snapshot.windows.map(\.id) == [.weekly, .monthly])
  }

  @Test func missingOptionalWindowsAndInvalidBody() async throws {
    let partial = Data(#"{"usage":{"weekly":{"status":"ok","percent":99,"resetsAt":"2026-12-28T00:00:00.000Z"},"monthly":{"status":"ok","percent":0,"resetsAt":"2027-01-22T12:16:23.000Z"}}}"#.utf8)
    let (client, _) = makeClient(data: partial)
    let snapshot = try await OpenCodeProvider(client: client, endpoint: endpoint)
      .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
    #expect(snapshot.windows.map(\.id) == [.weekly, .monthly])

    for body in [Data("{}".utf8), Data(#"{"usage":{}}"#.utf8), Data("not json".utf8)] {
      let (badClient, _) = makeClient(data: body)
      await #expect(throws: ProviderError.decode) {
        _ = try await OpenCodeProvider(client: badClient, endpoint: endpoint)
          .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
      }
    }

    let (unauthorized, _) = makeClient(status: 401)
    await #expect(throws: ProviderError.unauthorized) {
      _ = try await OpenCodeProvider(client: unauthorized, endpoint: endpoint)
        .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
    }

    let (forbidden, _) = makeClient(status: 403)
    await #expect(throws: ProviderError.forbidden) {
      _ = try await OpenCodeProvider(client: forbidden, endpoint: endpoint)
        .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
    }

    let (server, _) = makeClient(status: 500)
    await #expect(throws: ProviderError.server(500)) {
      _ = try await OpenCodeProvider(client: server, endpoint: endpoint)
        .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
    }
  }

  @Test func mapsWorkspaceAndMemberBudgetWhenScopePresent() async throws {
    let log = RequestLog()
    let client = StubHTTPClient { request in
      log.append(request)
      let url = request.url!
      let data: Data
      switch url.path {
      case "/inference/go/v1/usage":
        data = self.fixture()
      case "/console/api/v2/me":
        data = Data(#"""
        {
          "workspace": { "id": "wrk_1", "name": "Acme" },
          "credential": { "kind": "personal_key", "user": { "id": "user_1", "email": "a@example.test" } },
          "effective_role": "owner",
          "permissions": "all",
          "scopes": ["models:read", "budgets:read"]
        }
        """#.utf8)
      case "/console/api/v2/budgets/members":
        data = Data(#"""
        [
          {
            "user_id": "user_1",
            "email": "a@example.test",
            "limit_micro_cents": "1000000000",
            "spent_micro_cents": "250000000",
            "exceeded": false,
            "resets_at": "2027-01-23T10:30:45.000Z",
            "source": "custom"
          },
          {
            "user_id": "user_2",
            "email": "b@example.test",
            "limit_micro_cents": "2000000000",
            "spent_micro_cents": "0",
            "exceeded": false,
            "resets_at": null,
            "source": "custom"
          }
        ]
        """#.utf8)
      default:
        Issue.record("Unexpected request: \(url)")
        data = Data("{}".utf8)
      }
      let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (data, response)
    }
    let provider = OpenCodeProvider(client: client, endpoint: endpoint)
    let snap = try await provider.fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)

    #expect(snap.accountName == "Acme")
    #expect(snap.planName == nil)
    let limits = try #require(snap.details?.spendLimits)
    #expect(limits.count == 1)
    #expect(limits[0].scope == "budget")
    #expect(limits[0].limit == Money(amount: 10, currency: "USD"))
    #expect(limits[0].spent == Money(amount: Decimal(string: "2.5")!, currency: "USD"))
    #expect(limits[0].isLimited == false)
    #expect(limits[0].resetAt == ISO8601DateFormatter().date(from: "2027-01-23T10:30:45Z"))
  }

  @Test func skipsBudgetsWhenScopeMissing() async throws {
    let log = RequestLog()
    let client = StubHTTPClient { request in
      log.append(request)
      let url = request.url!
      let data: Data
      if url.path == "/console/api/v2/me" {
        data = Data(#"""
        {
          "workspace": { "id": "wrk_1", "name": "Acme" },
          "credential": { "kind": "personal_key", "user": { "id": "user_1" } },
          "effective_role": "member",
          "permissions": "restricted",
          "scopes": ["models:read"]
        }
        """#.utf8)
      } else {
        data = self.fixture()
      }
      let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (data, response)
    }
    let provider = OpenCodeProvider(client: client, endpoint: endpoint)
    let snap = try await provider.fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
    #expect(snap.accountName == "Acme")
    #expect(snap.details == nil)
    #expect(!log.requests.contains(where: { $0.url?.path == "/console/api/v2/budgets/members" }))
  }
}
