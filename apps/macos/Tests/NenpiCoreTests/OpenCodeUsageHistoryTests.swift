import Foundation
import Testing
@testable import NenpiCore

struct OpenCodeUsageHistoryTests {
  private let csv = "\u{FEFF}day,provider,model,requests,input_tokens,output_tokens,cache_read_tokens,cost_usd\r\n" +
    "2026-12-23,opencode,\"model,one\",10,100,20,30,1.25\r\n" +
    "2026-12-23,opencode,model-two,5,50,10,0,0.50\r\n" +
    "2026-12-22,opencode,\"Quoted \"\"Name\"\"\",2,10,5,1,0.25\r\n"

  @Test func csvParsingAndAggregation() throws {
    let export = try OpenCodeUsageHistoryClient.parseCSV(csv, workspaceName: "Acme")
    #expect(export.workspaceName == "Acme")
    #expect(export.days.map(\.day) == ["2026-12-22", "2026-12-23"])
    #expect(export.days[0].requests == 2)
    #expect(export.days[0].tokens == 16)
    #expect(export.days[0].cost == Money(amount: Decimal(string: "0.25")!, currency: "USD"))
    #expect(export.days[1].requests == 15)
    #expect(export.days[1].tokens == 210)
    #expect(export.days[1].cost == Money(amount: Decimal(string: "1.75")!, currency: "USD"))
    #expect(export.models.map(\.model) == ["model,one", "model-two", "Quoted \"Name\""])
    #expect(export.models[0].cost == Money(amount: Decimal(string: "1.25")!, currency: "USD"))
    #expect(export.models[1].requests == 5)
    #expect(export.models[2].tokens == 16)
  }

  @Test func csvParserHandlesQuotesAndCRLF() {
    let rows = CSVParser.parse("a,b\r\n\"x,y\",\"say \"\"hi\"\"\"\r\n\r\n")
    #expect(rows == [["a", "b"], ["x,y", "say \"hi\""]])
  }

  @Test func fetchesExportWithMemberFilterAndRange() async throws {
    let log = RequestLog()
    let client = StubHTTPClient { request in
      log.append(request)
      let path = request.url?.path ?? ""
      let data: Data
      let status: Int
      if path == "/console/api/v2/me" {
        data = Data(#"""
        {
          "workspace": { "id": "wrk_1", "name": "Acme" },
          "credential": { "kind": "personal_key", "user": { "id": "user_1" } },
          "effective_role": "owner",
          "permissions": "all",
          "scopes": ["models:read", "usage:read"]
        }
        """#.utf8)
        status = 200
      } else if path == "/console/api/v2/usage/export" {
        data = Data(self.csv.utf8)
        status = 200
      } else {
        data = Data()
        status = 404
      }
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (data, response)
    }
    let history = OpenCodeUsageHistoryClient(client: client)
    let export = try await history.fetch(apiKey: "key", range: .d7)
    #expect(export.workspaceName == "Acme")
    #expect(export.days.count == 2)

    let exportRequest = try #require(log.requests.first(where: { $0.url?.path == "/console/api/v2/usage/export" }))
    let query = URLComponents(url: exportRequest.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    #expect(query.contains(URLQueryItem(name: "range", value: "7d")))
    #expect(query.contains(URLQueryItem(name: "user_id", value: "user_1")))
    #expect(exportRequest.value(forHTTPHeaderField: "Authorization") == "Bearer key")
  }

  @Test func requiresUsageReadScopeAndMapsPermissionErrors() async throws {
    let me = Data(#"""
    {
      "workspace": { "id": "wrk_1", "name": "Acme" },
      "credential": { "kind": "personal_key", "user": { "id": "user_1" } },
      "scopes": ["models:read"]
    }
    """#.utf8)
    let noScope = StubHTTPClient { request in
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (me, response)
    }
    let noScopeClient = OpenCodeUsageHistoryClient(client: noScope)
    await #expect(throws: OpenCodeUsageHistoryError.permissionDenied) {
      _ = try await noScopeClient.fetch(apiKey: "key", range: .d30)
    }

    let forbidden = StubHTTPClient { request in
      let response = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
      return (Data(), response)
    }
    let forbiddenClient = OpenCodeUsageHistoryClient(client: forbidden)
    await #expect(throws: OpenCodeUsageHistoryError.permissionDenied) {
      _ = try await forbiddenClient.fetch(apiKey: "key", range: .d30)
    }

    let meWithUsage = Data(#"""
    {
      "workspace": { "id": "wrk_1", "name": "Acme" },
      "credential": { "kind": "personal_key", "user": { "id": "user_1" } },
      "scopes": ["models:read", "usage:read"]
    }
    """#.utf8)
    let forbiddenExport = StubHTTPClient { request in
      let isMe = request.url?.path == "/console/api/v2/me"
      let response = HTTPURLResponse(url: request.url!, statusCode: isMe ? 200 : 403, httpVersion: nil, headerFields: nil)!
      return (isMe ? meWithUsage : Data(), response)
    }
    let forbiddenExportClient = OpenCodeUsageHistoryClient(client: forbiddenExport)
    await #expect(throws: OpenCodeUsageHistoryError.permissionDenied) {
      _ = try await forbiddenExportClient.fetch(apiKey: "key", range: .d30)
    }

    let unauthorized = StubHTTPClient { request in
      let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
      return (Data(), response)
    }
    let unauthorizedClient = OpenCodeUsageHistoryClient(client: unauthorized)
    await #expect(throws: OpenCodeUsageHistoryError.unauthorized) {
      _ = try await unauthorizedClient.fetch(apiKey: "key", range: .d30)
    }
  }
}
