import Foundation
import Testing
@testable import NenpiCore

struct HTTPClientTests {
  struct Payload: Decodable, Equatable { let ok: Bool }

  private func response(_ code: Int) -> HTTPURLResponse {
    HTTPURLResponse(url: URL(string: "https://example.test/x")!, statusCode: code, httpVersion: nil, headerFields: nil)!
  }

  private func assertThrows(_ expected: ProviderError, _ body: () async throws -> Payload) async {
    do {
      _ = try await body()
      Issue.record("expected \(expected) to be thrown")
    } catch {
      #expect(error as? ProviderError == expected)
    }
  }

  @Test func fetchDecodesSuccess() async throws {
    let client = StubHTTPClient { _ in (Data(#"{"ok":true}"#.utf8), self.response(200)) }
    let value = try await client.fetch(Payload.self, request: URLRequest(url: URL(string: "https://example.test/x")!))
    #expect(value == Payload(ok: true))
  }

  @Test func statusMapping() async {
    let unauthorized = StubHTTPClient { _ in (Data(), self.response(401)) }
    await assertThrows(.unauthorized) {
      try await unauthorized.fetch(Payload.self, request: URLRequest(url: URL(string: "https://example.test/x")!))
    }
    let forbidden = StubHTTPClient { _ in (Data(), self.response(403)) }
    await assertThrows(.forbidden) {
      try await forbidden.fetch(Payload.self, request: URLRequest(url: URL(string: "https://example.test/x")!))
    }
    let server = StubHTTPClient { _ in (Data(), self.response(503)) }
    await assertThrows(.server(503)) {
      try await server.fetch(Payload.self, request: URLRequest(url: URL(string: "https://example.test/x")!))
    }
  }

  @Test func invalidJSONMapsToDecode() async {
    let client = StubHTTPClient { _ in (Data("not json".utf8), self.response(200)) }
    await assertThrows(.decode) {
      try await client.fetch(Payload.self, request: URLRequest(url: URL(string: "https://example.test/x")!))
    }
  }
}
