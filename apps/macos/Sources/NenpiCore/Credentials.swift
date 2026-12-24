import Foundation
import Security

public enum CredentialSource: Equatable, Sendable {
  case keychain, environment, authFile
}

struct ResolvedCredentials: Equatable, Sendable {
  let apiKey: String?
  let source: CredentialSource?
  let orgID: String?
  let keychainDenied: Bool

  init(apiKey: String?, source: CredentialSource?, orgID: String?, keychainDenied: Bool = false) {
    self.apiKey = apiKey
    self.source = source
    self.orgID = orgID
    self.keychainDenied = keychainDenied
  }

  var isMissing: Bool { apiKey == nil }

  var providerCredentials: ProviderCredentials? {
    guard let apiKey else { return nil }
    return ProviderCredentials(apiKey: apiKey, orgID: orgID)
  }
}

protocol CredentialResolver: Sendable {
  func resolve(_ provider: ProviderID) -> ResolvedCredentials
}

public enum KeychainReadResult: Equatable, Sendable {
  case found(String)
  case missing
  case denied
}

public protocol KeychainClient: Sendable {
  func read(service: String, account: String) -> KeychainReadResult
  func save(_ value: String, service: String, account: String) -> Bool
  func delete(service: String, account: String)
}

enum KeychainAccount {
  static let commandCode = "commandCode"
  static let openCodeGo = "openCodeGo"
  static let openCodeOrgID = "openCodeGo.orgID"
  static let deepSeek = "deepSeek"
}

public struct SystemKeychain: KeychainClient {
  public init() {}

  public func read(service: String, account: String) -> KeychainReadResult {
    var query = baseQuery(service: service, account: account)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: AnyObject?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    switch status {
    case errSecSuccess:
      guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
        return .missing
      }
      return .found(value)
    case errSecItemNotFound:
      return .missing
    default:
      return .denied
    }
  }

  public func save(_ value: String, service: String, account: String) -> Bool {
    let query = baseQuery(service: service, account: account)
    let data = Data(value.utf8)
    let attributes = [kSecValueData as String: data]
    let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    if status == errSecSuccess { return true }
    guard status == errSecItemNotFound else { return false }
    var item = query
    item[kSecValueData as String] = data
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
  }

  public func delete(service: String, account: String) {
    let query = baseQuery(service: service, account: account)
    SecItemDelete(query as CFDictionary)
  }

  private func baseQuery(service: String, account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account
    ]
  }
}

struct SystemCredentialResolver: CredentialResolver {
  static let service = "dev.mojoaar.nenpi"

  private let keychain: any KeychainClient
  private let environment: [String: String]
  private let homeDirectory: URL

  init(
    keychain: any KeychainClient = SystemKeychain(),
    environment: [String: String] = ProcessInfo.processInfo.environment,
    homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
  ) {
    self.keychain = keychain
    self.environment = environment
    self.homeDirectory = homeDirectory
  }

  func resolve(_ provider: ProviderID) -> ResolvedCredentials {
    switch provider {
    case .commandCode:
      let keychainResult = keychain.read(service: Self.service, account: KeychainAccount.commandCode)
      if case .found(let raw) = keychainResult, let key = trimmed(raw) {
        return ResolvedCredentials(apiKey: key, source: .keychain, orgID: nil)
      }
      if let key = trimmed(environment["COMMAND_CODE_API_KEY"]) {
        return ResolvedCredentials(apiKey: key, source: .environment, orgID: nil)
      }
      if let key = authFileAPIKey() {
        return ResolvedCredentials(apiKey: key, source: .authFile, orgID: nil)
      }
      if case .denied = keychainResult {
        return denied()
      }
      return missing()
    case .openCodeGo:
      let keychainResult = keychain.read(service: Self.service, account: KeychainAccount.openCodeGo)
      switch keychainResult {
      case .found(let raw):
        guard let key = trimmed(raw) else { return missing() }
        let orgID: String?
        if case .found(let rawOrg) = keychain.read(service: Self.service, account: KeychainAccount.openCodeOrgID) {
          orgID = trimmed(rawOrg)
        } else {
          orgID = nil
        }
        return ResolvedCredentials(apiKey: key, source: .keychain, orgID: orgID)
      case .missing:
        return missing()
      case .denied:
        return denied()
      }
    case .deepSeek:
      let keychainResult = keychain.read(service: Self.service, account: KeychainAccount.deepSeek)
      if case .found(let raw) = keychainResult, let key = trimmed(raw) {
        return ResolvedCredentials(apiKey: key, source: .keychain, orgID: nil)
      }
      if let key = trimmed(environment["DEEPSEEK_API_KEY"]) {
        return ResolvedCredentials(apiKey: key, source: .environment, orgID: nil)
      }
      if case .denied = keychainResult {
        return denied()
      }
      return missing()
    }
  }

  private func authFileAPIKey() -> String? {
    let url = homeDirectory.appendingPathComponent(".commandcode/auth.json")
    guard let data = try? Data(contentsOf: url),
          let file = try? JSONDecoder().decode(AuthFile.self, from: data) else {
      return nil
    }
    return trimmed(file.apiKey)
  }

  private func trimmed(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  private func missing() -> ResolvedCredentials {
    ResolvedCredentials(apiKey: nil, source: nil, orgID: nil)
  }

  private func denied() -> ResolvedCredentials {
    ResolvedCredentials(apiKey: nil, source: nil, orgID: nil, keychainDenied: true)
  }

  private struct AuthFile: Decodable {
    let apiKey: String?
  }
}
