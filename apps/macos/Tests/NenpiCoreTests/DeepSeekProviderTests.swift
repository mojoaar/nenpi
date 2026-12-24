import Foundation
import Testing
@testable import NenpiCore

struct DeepSeekProviderTests {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let endpoint = URL(string: "https://api.deepseek.com/user/balance")!

  private func makeClient(status: Int = 200, body: Data) -> (StubHTTPClient, RequestLog) {
    let log = RequestLog()
    let client = StubHTTPClient { request in
      log.append(request)
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (body, response)
    }
    return (client, log)
  }

  @Test func mapsBalancesAndAvailability() async throws {
    let body = Data(#"""
    {
      "is_available": false,
      "balance_infos": [
        { "currency": "CNY", "total_balance": "110.00", "granted_balance": "10.00", "topped_up_balance": "100.00" },
        { "currency": "USD", "total_balance": "12.50", "granted_balance": "2.50", "topped_up_balance": "10.00" }
      ]
    }
    """#.utf8)
    let (client, log) = makeClient(body: body)
    let provider = DeepSeekProvider(client: client, endpoint: endpoint)
    let snapshot = try await provider.fetch(credentials: ProviderCredentials(apiKey: "ds-key", orgID: nil), now: now)

    #expect(snapshot.provider == .deepSeek)
    #expect(snapshot.planName == nil)
    #expect(snapshot.accountName == nil)
    #expect(snapshot.windows.map(\.id) == [.balanceUSD, .balanceCNY])
    #expect(snapshot.windows[0].value == .remainingCredits(Money(amount: Decimal(string: "12.50")!, currency: "USD")))
    #expect(snapshot.windows[1].value == .remainingCredits(Money(amount: Decimal(string: "110.00")!, currency: "CNY")))
    #expect(snapshot.windows.allSatisfy { !$0.isLimited && $0.level == .normal })
    #expect(snapshot.details?.balanceUnavailable == true)
    #expect(snapshot.details?.balanceBreakdowns == [
      PrepaidBalanceBreakdown(
        granted: Money(amount: Decimal(string: "2.50")!, currency: "USD"),
        toppedUp: Money(amount: Decimal(string: "10.00")!, currency: "USD")
      ),
      PrepaidBalanceBreakdown(
        granted: Money(amount: Decimal(string: "10.00")!, currency: "CNY"),
        toppedUp: Money(amount: Decimal(string: "100.00")!, currency: "CNY")
      ),
    ])

    let request = try #require(log.requests.first)
    #expect(request.httpMethod == "GET")
    #expect(request.url == endpoint)
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ds-key")
  }

  @Test func singleCurrencyAvailableHasNoWarning() async throws {
    let body = Data(#"{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"3.25"}]}"#.utf8)
    let (client, _) = makeClient(body: body)
    let snapshot = try await DeepSeekProvider(client: client, endpoint: endpoint)
      .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
    #expect(snapshot.windows.map(\.id) == [.balanceUSD])
    #expect(snapshot.details?.balanceUnavailable == false)
    #expect(snapshot.details?.balanceBreakdowns.isEmpty == true)
  }

  @Test func malformedOrMissingBreakdownKeepsTotalBalance() async throws {
    for json in [
      #"{"currency":"USD","total_balance":"3.25","granted_balance":"bad","topped_up_balance":"1.00"}"#,
      #"{"currency":"USD","total_balance":"3.25","topped_up_balance":"1.00"}"#,
      #"{"currency":"USD","total_balance":"3.25","granted_balance":"1.00","topped_up_balance":"-2.00"}"#,
    ] {
      let body = Data(#"{"is_available":true,"balance_infos":[\#(json)]}"#.utf8)
      let (client, _) = makeClient(body: body)
      let snapshot = try await DeepSeekProvider(client: client, endpoint: endpoint)
        .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
      #expect(snapshot.windows.map(\.id) == [.balanceUSD])
      #expect(snapshot.details?.balanceBreakdowns.isEmpty == true)
    }
  }

  @Test func invalidOrMissingBalancesFailDecode() async {
    for body in [Data("not json".utf8), Data(#"{"is_available":true,"balance_infos":[]}"#.utf8), Data(#"{"is_available":true,"balance_infos":[{"currency":"EUR","total_balance":"10.00"}]}"#.utf8), Data(#"{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"bad"}]}"#.utf8)] {
      let (client, _) = makeClient(body: body)
      await #expect(throws: ProviderError.decode) {
        _ = try await DeepSeekProvider(client: client, endpoint: endpoint)
          .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
      }
    }
  }

  @Test func mapsHTTPErrors() async {
    let body = Data(#"{"is_available":true,"balance_infos":[]}"#.utf8)
    for (status, expected) in [(401, ProviderError.unauthorized), (403, ProviderError.forbidden), (500, ProviderError.server(500))] {
      let (client, _) = makeClient(status: status, body: body)
      await #expect(throws: expected) {
        _ = try await DeepSeekProvider(client: client, endpoint: endpoint)
          .fetch(credentials: ProviderCredentials(apiKey: "key", orgID: nil), now: now)
      }
    }
  }
}
