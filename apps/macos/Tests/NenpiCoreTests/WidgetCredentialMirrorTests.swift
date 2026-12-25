import Foundation
import Testing
@testable import NenpiCore

struct WidgetCredentialMirrorTests {
  private func makeHome(auth: String? = nil) throws -> URL {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: home.appendingPathComponent(".commandcode"),
      withIntermediateDirectories: true
    )
    if let auth {
      try auth.write(
        to: home.appendingPathComponent(".commandcode/auth.json"),
        atomically: true,
        encoding: .utf8
      )
    }
    return home
  }

  @Test func mirrorStoreRoundTripAndRejectsBadPayloads() throws {
    let keychain = FakeKeychain()
    let mirror = WidgetCredentialMirror(apiKey: " file-key ", orgID: " org-1 ")
    #expect(WidgetCredentialMirrorStore.save(mirror, for: .commandCode, keychain: keychain))
    #expect(
      WidgetCredentialMirrorStore.load(for: .commandCode, keychain: keychain)
        == WidgetCredentialMirror(apiKey: "file-key", orgID: "org-1")
    )

    let account = WidgetCredentialMirrorStore.account(for: .commandCode)
    for bad in [
      #"{"version":2,"apiKey":"old"}"#,
      "not json",
      #"{"version":1,"apiKey":"   "}"#,
    ] {
      keychain.save(bad, service: WidgetSharedSettings.keychainService, account: account)
      #expect(WidgetCredentialMirrorStore.load(for: .commandCode, keychain: keychain) == nil)
    }
  }

  @Test func mirroringResolverMirrorsAuthFileAndEnvironment() throws {
    let home = try makeHome(auth: #"{"apiKey":"file-key"}"#)
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    let base = SystemCredentialResolver(
      keychain: keychain,
      environment: ["DEEPSEEK_API_KEY": " env-ds "],
      homeDirectory: home
    )
    let resolver = WidgetCredentialMirroringResolver(base: base, keychain: keychain)

    let command = resolver.resolve(.commandCode)
    #expect(command.apiKey == "file-key")
    #expect(command.source == .authFile)
    #expect(
      WidgetCredentialMirrorStore.load(for: .commandCode, keychain: keychain)
        == WidgetCredentialMirror(apiKey: "file-key")
    )

    let deepSeek = resolver.resolve(.deepSeek)
    #expect(deepSeek.apiKey == "env-ds")
    #expect(deepSeek.source == .environment)
    #expect(
      WidgetCredentialMirrorStore.load(for: .deepSeek, keychain: keychain)
        == WidgetCredentialMirror(apiKey: "env-ds")
    )

    let widgetResolver = KeychainOnlyCredentialResolver(keychain: keychain)
    #expect(widgetResolver.resolve(.commandCode).apiKey == "file-key")
    #expect(widgetResolver.resolve(.deepSeek).apiKey == "env-ds")
  }

  @Test func primaryKeychainWinsAndClearsStaleMirror() throws {
    let home = try makeHome(auth: #"{"apiKey":"file-key"}"#)
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    WidgetCredentialMirrorStore.save(
      WidgetCredentialMirror(apiKey: "stale-file-key"),
      for: .commandCode,
      keychain: keychain
    )
    keychain.save(
      "primary-key",
      service: SystemCredentialResolver.service,
      account: KeychainAccount.commandCode
    )
    let resolver = WidgetCredentialMirroringResolver(
      base: SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home),
      keychain: keychain
    )

    let resolved = resolver.resolve(.commandCode)
    #expect(resolved.apiKey == "primary-key")
    #expect(resolved.source == .keychain)
    #expect(WidgetCredentialMirrorStore.load(for: .commandCode, keychain: keychain) == nil)

    let widgetResolver = KeychainOnlyCredentialResolver(keychain: keychain)
    #expect(widgetResolver.resolve(.commandCode).apiKey == "primary-key")
  }

  @Test func missingCredentialsClearStaleMirrorAndDeniedIsPreserved() throws {
    let home = try makeHome()
    defer { try? FileManager.default.removeItem(at: home) }
    let keychain = FakeKeychain()
    WidgetCredentialMirrorStore.save(
      WidgetCredentialMirror(apiKey: "stale"),
      for: .commandCode,
      keychain: keychain
    )
    let resolver = WidgetCredentialMirroringResolver(
      base: SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home),
      keychain: keychain
    )

    #expect(resolver.resolve(.commandCode).isMissing)
    #expect(WidgetCredentialMirrorStore.load(for: .commandCode, keychain: keychain) == nil)

    let widgetResolver = KeychainOnlyCredentialResolver(keychain: keychain)
    #expect(widgetResolver.resolve(.commandCode).isMissing)

    keychain.deniedAccounts.insert(KeychainAccount.deepSeek)
    #expect(resolver.resolve(.deepSeek).keychainDenied)
    let denied = widgetResolver.resolve(.deepSeek)
    #expect(denied.isMissing)
    #expect(denied.keychainDenied)
  }

  @Test func widgetResolverFallsBackToMirrorEvenWhenPrimaryDenied() throws {
    let keychain = FakeKeychain()
    WidgetCredentialMirrorStore.save(
      WidgetCredentialMirror(apiKey: "mirror-key"),
      for: .deepSeek,
      keychain: keychain
    )
    keychain.deniedAccounts.insert(KeychainAccount.deepSeek)
    let resolver = KeychainOnlyCredentialResolver(keychain: keychain)

    let resolved = resolver.resolve(.deepSeek)
    #expect(resolved.apiKey == "mirror-key")
    #expect(resolved.source == .keychain)
    #expect(!resolved.keychainDenied)
  }

  @Test func widgetResolverUsesPrimaryOpenCodeOrgIDThenMirrorOrgID() throws {
    let keychain = FakeKeychain()
    WidgetCredentialMirrorStore.save(
      WidgetCredentialMirror(apiKey: "mirror-opencode", orgID: "org-mirror"),
      for: .openCodeGo,
      keychain: keychain
    )
    keychain.save(
      "org-primary",
      service: SystemCredentialResolver.service,
      account: KeychainAccount.openCodeOrgID
    )
    let resolver = KeychainOnlyCredentialResolver(keychain: keychain)

    let withPrimaryOrg = resolver.resolve(.openCodeGo)
    #expect(withPrimaryOrg.apiKey == "mirror-opencode")
    #expect(withPrimaryOrg.orgID == "org-primary")

    keychain.delete(
      service: SystemCredentialResolver.service,
      account: KeychainAccount.openCodeOrgID
    )
    let withMirrorOrg = resolver.resolve(.openCodeGo)
    #expect(withMirrorOrg.apiKey == "mirror-opencode")
    #expect(withMirrorOrg.orgID == "org-mirror")
  }

  @Test @MainActor func appModelMirrorsAuthFileCredentialOnReload() throws {
    let home = try makeHome(auth: #"{"apiKey":"file-key"}"#)
    defer { try? FileManager.default.removeItem(at: home) }
    let suite = "WidgetCredentialMirrorTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let keychain = FakeKeychain()
    let base = SystemCredentialResolver(keychain: keychain, environment: [:], homeDirectory: home)
    let resolver = WidgetCredentialMirroringResolver(base: base, keychain: keychain)
    _ = AppModel(
      defaults: defaults,
      keychain: keychain,
      resolver: resolver,
      providers: [],
      localeDirectory: TestPaths.localesDirectory,
      now: Date.init,
      preferredLanguages: ["en-US"]
    )

    #expect(
      WidgetCredentialMirrorStore.load(for: .commandCode, keychain: keychain)
        == WidgetCredentialMirror(apiKey: "file-key")
    )
  }

  @Test func idempotentKeychainMirrorAndSettingsWrites() {
    let keychain = FakeKeychain()
    let mirror = WidgetCredentialMirror(apiKey: "file-key", orgID: "org-1")
    #expect(WidgetCredentialMirrorStore.save(mirror, for: .commandCode, keychain: keychain))
    #expect(keychain.saveCount == 1)
    #expect(WidgetCredentialMirrorStore.save(mirror, for: .commandCode, keychain: keychain))
    #expect(keychain.saveCount == 1)

    WidgetCredentialMirrorStore.clear(for: .commandCode, keychain: keychain)
    #expect(keychain.deleteCount == 1)
    WidgetCredentialMirrorStore.clear(for: .commandCode, keychain: keychain)
    #expect(keychain.deleteCount == 1)

    let settings = WidgetSharedSettings(language: "da")
    #expect(settings.save(keychain: keychain))
    #expect(keychain.saveCount == 2)
    #expect(settings.save(keychain: keychain))
    #expect(keychain.saveCount == 2)
  }
}
