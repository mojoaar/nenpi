import Foundation
import Testing
@testable import NenpiCore

struct CommandCodeUsageSummaryTests {
  @Test func parsesSummaryAndBuildsQuery() async throws {
    let log = RequestLog()
    let body = Data(#"""
    {
      "periodBasis": "billing-period",
      "periodStart": "2026-12-23T10:30:45.000Z",
      "totalCost": 26.07,
      "totalCount": 1304,
      "completedCount": 1300,
      "failedCount": 4,
      "totalTokens": 270416731,
      "totalTokensIn": 200000000,
      "totalTokensOut": 70416731,
      "averageCost": 0.02,
      "successRate": 99.5,
      "totalMonthlyCredits": 27.937,
      "totalPurchasedCredits": 1.5,
      "totalFreeCredits": 0.25,
      "totalCredits": 29.687,
      "daily": []
    }
    """#.utf8)
    let client = StubHTTPClient { request in
      log.append(request)
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (body, response)
    }
    let summaryClient = CommandCodeUsageSummaryClient(client: client)
    let since = Date(timeIntervalSince1970: 1_798_000_000)
    let summary = try await summaryClient.fetch(apiKey: "key", orgID: "org_1", since: since)

    #expect(summary.periodBasis == "billing-period")
    #expect(summary.periodStart == ISO8601Parser.date(from: "2026-12-23T10:30:45.000Z"))
    #expect(summary.totalCost == Money(amount: Decimal(string: "26.07")!, currency: "USD"))
    #expect(summary.totalCount == 1304)
    #expect(summary.completedCount == 1300)
    #expect(summary.failedCount == 4)
    #expect(summary.totalTokens == 270416731)
    #expect(summary.totalTokensIn == 200000000)
    #expect(summary.totalTokensOut == 70416731)
    #expect(summary.averageCost == Money(amount: Decimal(string: "0.02")!, currency: "USD"))
    #expect(summary.successRate == 99.5)
    #expect(summary.totalMonthlyCredits == Money(amount: Decimal(string: "27.937")!, currency: "USD"))
    #expect(summary.totalPurchasedCredits == Money(amount: Decimal(string: "1.5")!, currency: "USD"))
    #expect(summary.totalFreeCredits == Money(amount: Decimal(string: "0.25")!, currency: "USD"))
    #expect(summary.totalCredits == Money(amount: Decimal(string: "29.687")!, currency: "USD"))

    let request = try #require(log.requests.first)
    #expect(request.url?.path == "/v1/usage/summary")
    let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    #expect(query.contains(URLQueryItem(name: "orgId", value: "org_1")))
    #expect(query.contains(URLQueryItem(name: "since", value: ISO8601Parser.string(from: since))))
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer key")
  }

  @Test func toleratesMissingFieldsAndMapsErrors() async throws {
    let client = StubHTTPClient { request in
      let body: Data
      let status: Int
      if request.url?.query?.contains("since") == true {
        body = Data("{}".utf8)
        status = 200
      } else if request.url?.absoluteString.contains("orgId") == true {
        body = Data()
        status = 403
      } else {
        body = Data("not json".utf8)
        status = 200
      }
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (body, response)
    }
    let summaryClient = CommandCodeUsageSummaryClient(client: client)
    let empty = try await summaryClient.fetch(apiKey: "key", orgID: nil, since: Date())
    #expect(empty.totalCost == nil)
    #expect(empty.totalCount == nil)

    await #expect(throws: ProviderError.forbidden) {
      _ = try await summaryClient.fetch(apiKey: "key", orgID: "org_1", since: nil)
    }
    await #expect(throws: ProviderError.decode) {
      _ = try await summaryClient.fetch(apiKey: "key", orgID: nil, since: nil)
    }
  }
}
