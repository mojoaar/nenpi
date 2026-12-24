import Foundation

struct ProviderCredentials: Equatable, Sendable {
  let apiKey: String
  let orgID: String?
}

protocol UsageProvider: Sendable {
  var id: ProviderID { get }
  func fetch(credentials: ProviderCredentials, now: Date) async throws -> ProviderSnapshot
}

enum ProviderError: Error, Equatable, Sendable {
  case unauthorized
  case forbidden
  case network
  case server(Int)
  case decode
  case missingCredentials
  case keychainDenied
  case unknown

  var messageKey: String {
    switch self {
    case .unauthorized: return "error.unauthorized"
    case .forbidden: return "error.forbidden"
    case .network: return "error.network"
    case .server: return "error.server"
    case .decode: return "error.decode"
    case .missingCredentials: return "error.missingCredentials"
    case .keychainDenied: return "error.keychainDenied"
    case .unknown: return "error.unknown"
    }
  }
}

public enum UsageLevel: Equatable, Sendable {
  case normal, warning, reached
}
