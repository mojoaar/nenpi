import Foundation

protocol HTTPClient: Sendable {
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

struct URLSessionHTTPClient: HTTPClient {
  private let session: URLSession

  init(session: URLSession = URLSessionHTTPClient.makeEphemeralSession()) {
    self.session = session
  }

  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    var request = request
    request.timeoutInterval = 15
    do {
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse else { throw ProviderError.unknown }
      return (data, http)
    } catch is URLError {
      throw ProviderError.network
    } catch let error as ProviderError {
      throw error
    }
  }

  static func makeEphemeralSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 15
    return URLSession(configuration: configuration)
  }
}

extension HTTPClient {
  func fetch<T: Decodable>(_ type: T.Type, request: URLRequest) async throws -> T {
    let data = try await fetchData(request)
    do {
      return try JSONDecoder().decode(T.self, from: data)
    } catch {
      throw ProviderError.decode
    }
  }

  func fetchData(_ request: URLRequest) async throws -> Data {
    let (data, response) = try await send(request)
    switch response.statusCode {
    case 200..<300:
      return data
    case 401:
      throw ProviderError.unauthorized
    case 403:
      throw ProviderError.forbidden
    default:
      throw ProviderError.server(response.statusCode)
    }
  }
}
