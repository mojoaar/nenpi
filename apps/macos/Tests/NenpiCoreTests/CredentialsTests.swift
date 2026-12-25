import Foundation
import Testing
@testable import NenpiCore

final class FakeKeychain: KeychainClient, @unchecked Sendable {
  var values: [String: String]
  var deniedAccounts: Set<String> = []
  var readCount = 0
  var saveCount = 0
  var deleteCount = 0
  init(_ values: [String: String] = [:]) { self.values = values }
  func read(service: String, account: String) -> KeychainReadResult {
    readCount += 1
    if deniedAccounts.contains(account) { return .denied }
    if let value = values[account] { return .found(value) }
    return .missing
  }
  func save(_ value: String, service: String, account: String) -> Bool { saveCount += 1; values[account] = value; return true }
  func delete(service: String, account: String) { deleteCount += 1; values[account] = nil }
}

struct CredentialsTests {
  private func makeHome() throws -> URL {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: home.appendingPathComponent(".commandcode"), withIntermediateDirectories: true)
    return home
  }

  private func writeAuth(_ body: String, in home: URL) throws {
    try body.write(to: home.appendingPathComponent(".commandcode/auth.json"), atomically: true, encoding: .utf8)
  }

  @Test func commandCodePrecedence() throws {
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    try writeAuth(#"{"apiKey":"file-key"}"#, in: home)

    let keychain = FakeKeychain(["commandCode": "kc-key"])
    let resolver = SystemCredentialResolver(
      keychain: keychain,
      environment: ["COMMAND_CODE_API_KEY": "env-key"],
      homeDirectory: home
    )
    #expect(resolver.resolve(.commandCode) == ResolvedCredentials(apiKey: "kc-key", source: .keychain, orgID: nil))

    keychain.values = [:]
    #expect(resolver.resolve(.commandCode) == ResolvedCredentials(apiKey: "env-key", source: .environment, orgID: nil))

    let envEmpty = SystemCredentialResolver(
      keychain: FakeKeychain(),
      environment: ["COMMAND_CODE_API_KEY": "   "],
      homeDirectory: home
    )
    #expect(envEmpty.resolve(.commandCode) == ResolvedCredentials(apiKey: "file-key", source: .authFile, orgID: nil))
  }

  @Test func malformedOrEmptyAuthFileIsMissing() throws {
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    for body in [#"{"apiKey":"   "}"#, "not json", "{}"] {
      try writeAuth(body, in: home)
      let resolver = SystemCredentialResolver(keychain: FakeKeychain(), environment: [:], homeDirectory: home)
      #expect(resolver.resolve(.commandCode).isMissing, "\(body)")
      #expect(resolver.resolve(.commandCode).source == nil)
    }
  }

  @Test func openCodeUsesKeychainOnlyAndTrimsWhitespace() throws {
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let resolver = SystemCredentialResolver(
      keychain: FakeKeychain(["openCodeGo": " oc-key ", "openCodeGo.orgID": "org_1"]),
      environment: ["OPENCODE_API_KEY": "ignored"],
      homeDirectory: home
    )
    #expect(resolver.resolve(.openCodeGo) == ResolvedCredentials(apiKey: "oc-key", source: .keychain, orgID: "org_1"))

    let missing = SystemCredentialResolver(keychain: FakeKeychain(), environment: [:], homeDirectory: home)
    #expect(missing.resolve(.openCodeGo).isMissing)
  }

  @Test func deepSeekUsesKeychainThenEnvironment() throws {
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain(["deepSeek": " kc-ds "])
    let resolver = SystemCredentialResolver(
      keychain: keychain,
      environment: ["DEEPSEEK_API_KEY": "env-ds"],
      homeDirectory: home
    )
    #expect(resolver.resolve(.deepSeek) == ResolvedCredentials(apiKey: "kc-ds", source: .keychain, orgID: nil))

    keychain.values = [:]
    #expect(resolver.resolve(.deepSeek) == ResolvedCredentials(apiKey: "env-ds", source: .environment, orgID: nil))

    let missing = SystemCredentialResolver(keychain: FakeKeychain(), environment: [:], homeDirectory: home)
    #expect(missing.resolve(.deepSeek).isMissing)
  }

  @Test func keychainDenialIsDistinctFromMissing() throws {
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    keychain.deniedAccounts = ["openCodeGo", "commandCode"]
    let resolver = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)

    let openCode = resolver.resolve(.openCodeGo)
    #expect(openCode.isMissing)
    #expect(openCode.keychainDenied)

    let commandCode = resolver.resolve(.commandCode)
    #expect(commandCode.isMissing)
    #expect(commandCode.keychainDenied)

    keychain.deniedAccounts = ["commandCode"]
    let envResolver = SystemCredentialResolver(
      keychain: keychain,
      environment: ["COMMAND_CODE_API_KEY": "env-key"],
      homeDirectory: home
    )
    #expect(envResolver.resolve(.commandCode) == ResolvedCredentials(apiKey: "env-key", source: .environment, orgID: nil))
  }
}
