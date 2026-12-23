import Foundation
@testable import NenpiCore

final class StubHTTPClient: HTTPClient, @unchecked Sendable {
  var respond: (URLRequest) async throws -> (Data, HTTPURLResponse)

  init(_ respond: @escaping (URLRequest) async throws -> (Data, HTTPURLResponse)) {
    self.respond = respond
  }

  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    try await respond(request)
  }
}
