# AGENTS.md

Working notes for anyone (human or agent) changing Nenpi.

## What this is

Native macOS menu-bar app in Swift + SwiftUI (AppKit `NSStatusItem` +
`NSPopover`), built with SwiftPM into a universal `.app` by
`apps/macos/scripts/build-app.sh`. No Xcode project, no third-party Swift
packages. `apps/macos/Sources/NenpiCore` holds models, formatters,
localization, HTTP, providers, credentials and the usage store;
`apps/macos/Sources/Nenpi` is the thin app shell and SwiftUI views;
`apps/macos/Sources/NenpiWidget` is the WidgetKit extension with Cards, Focus,
Rings and Dense widgets. `apps/android` is the standalone Android companion
(Kotlin, Jetpack Compose, Glance widgets, WorkManager, Android Keystore),
sharing `shared/locales`, `shared/branding`, and `docs/providers.md`; Phase 1
ships usage and widgets and daily chat is planned for Phase 2. The future Linux
tray app lives in `apps/linux` and shares the same assets and provider docs.

Read `docs/providers.md` before touching provider endpoints or mappings, and
`docs/brand.md` before touching icons, colours or UI copy.

## Commands

```sh
swift test --package-path apps/macos
bash apps/macos/scripts/build-app.sh
bash -n apps/macos/scripts/build-app.sh
bash scripts/export-branding.sh   # only when branding SVGs change; needs rsvg-convert + iconutil
```

- Tests use **Swift Testing** (`import Testing`, `@Test`, `#expect`), not
  XCTest.
- This repo often lives on an exFAT external volume. exFAT breaks codesigning
  of `.xctest` bundles inside `.build`; pass an internal APFS scratch path for
  local tests:

  ```sh
  swift test --package-path apps/macos --scratch-path /private/var/folders/5c/pqk6kqvn3fs1qwdv_hrc1jvh0000gn/T/opencode/nenpi-build
  ```

  CI uses the default path. `build-app.sh` already stages in an internal APFS
  temp directory and packages with `ditto --norsrc --noextattr --noacl` and
  `COPYFILE_DISABLE=1`.
- exFAT constantly regenerates AppleDouble `._*` files. Delete them before
  every `git add`, commit, or archive check:

  ```sh
  find . -name '._*' -not -path './.git/*' -delete
  find .git -name '._*' -delete
  ```

  If git prints `non-monotonic index .git/objects/pack/._pack...`, run that
  cleanup again. Never commit `._*`, `.build/`, `dist/` or `*.xcuserstate`.
- `build-app.sh` also builds the universal `NenpiWidget` extension appex,
  signs it with its sandbox/network entitlements, and generates App Intents
  metadata with Xcode's `appintentsmetadataprocessor`. Xcode must be installed.
  The widget target links `_NSExtensionMain` via `Package.swift` linker settings;
  without that entry point WidgetKit extensions crash in ExtensionFoundation.


Android build commands (from `apps/android`):

```sh
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME="/opt/homebrew/share/android-commandlinetools"
cd apps/android
./gradlew :app:testDebugUnitTest :app:assembleDebug
./gradlew :app:lintDebug
```

On exFAT the `settings.gradle.kts` redirects Gradle build dirs to
`java.io.tmpdir/nenpi-android-build` so AppleDouble `._*` files do not break
the Android resource parser.

## Release and commits

- Conventional Commits with a scope, for example `feat(popover): ...`,
  `fix(opencode): ...`, `docs: ...`, `ci(release): ...`.
- Semantic Versioning with independent platform versions: macOS
  `apps/macos/version.txt` and Android `apps/android/version.txt`.
- release-please (`release-type: simple`) tracks `apps/macos` and
  `apps/android` separately, opens per-platform release PRs, updates each
  platform's `version.txt` and `CHANGELOG.md`, and tags `macos-vX.Y.Z` or
  `android-vX.Y.Z` with separate GitHub Releases.
- Never hand-edit `CHANGELOG.md`. Do not reuse a platform tag format for the
  other platform.
- After a macOS version bump, run `python3 scripts/site-config.py` so the static
  site header version, JSON-LD `softwareVersion`, and platform download links
  follow `apps/macos/version.txt` and `apps/android/version.txt`.
- After building the release zip, run `python3 scripts/app-size.py` to sync the
  download-size claim in `site/index.html` and `README.md`, then verify with
  `python3 scripts/app-size.py --check`.
- Release artifacts come from GitHub Releases only: no App Store, no Sparkle.
- macOS release asset: `Nenpi-<macos-version>.zip` on `macos-v<version>`.
  Android release asset: `Nenpi-android-<android-version>.apk` on
  `android-v<version>`.
- GitHub-hosted runners can queue indefinitely. If `release.yml` does not
  attach the macOS zip, build locally with `bash apps/macos/scripts/build-app.sh`,
  verify it, and upload `dist/Nenpi-X.Y.Z.zip` with
  `gh release upload macos-vX.Y.Z dist/Nenpi-X.Y.Z.zip --clobber`.
- Build and upload the Android release APK manually with the dedicated release
  signing key. On this machine the keystore and `signing.env` live in
  `~/.config/nenpi/android-release/` (mode 600, outside the repo); the env file
  sets `NENPI_ANDROID_KEYSTORE`, `NENPI_ANDROID_KEYSTORE_PASSWORD`,
  `NENPI_ANDROID_KEY_ALIAS`, and `NENPI_ANDROID_KEY_PASSWORD`. Source it, run
  `./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleRelease` under
  `apps/android`, copy `app-release.apk` to `dist/Nenpi-android-<version>.apk`,
  verify the signature with `apksigner verify --print-certs` and badging with
  `aapt2 dump badging`, then run
  `gh release upload android-vX.Y.Z dist/Nenpi-android-X.Y.Z.apk --clobber`.
  Never commit the keystore or passwords. Older debug-signed installs must be
  uninstalled before installing a release-signed APK; stored provider keys are
  lost and must be re-entered.

## Secrets

- Never put API keys in the repo, fixtures, logs, preferences, commits or chat.
- In the app: Keychain service `dev.mojoaar.nenpi`, accounts `commandCode`,
  `openCodeGo`, optional `openCodeGo.orgID`, and `deepSeek`. Command Code also
  accepts `COMMAND_CODE_API_KEY` and `~/.commandcode/auth.json`; DeepSeek also
  accepts `DEEPSEEK_API_KEY`.
- Widgets are sandboxed and never read or write the Keychain. The host
  publishes widget settings and provider cards to
  `/Users/Shared/Nenpi/widget-state.json` (directory `0700`); the widget
  entitlement only allows read-only access to that file. No credentials are
  written to the shared file.
- Android stores provider keys only in `AndroidSecretStore` (Android Keystore
  AES-GCM backed by private SharedPreferences `nenpi_secrets`). It never reads
  the Command Code auth file or environment variables; keys are entered in the
  app. Cloud backup/data transfer excludes app preferences.
- Tests use fixtures and stub HTTP/keychain clients. Never call live APIs from
  tests.

## Localization and formatting

- All UI strings live in `shared/locales/*.json`; key sets and placeholders must
  stay identical across every locale (parity test). Add new keys to every locale.
- Dates are ISO `yyyy-MM-dd`, times 24-hour `HH:mm`, combined
  `yyyy-MM-dd HH:mm`, in every language. Use `Formatters`; never locale-default
  date formats.
- Money stays a decimal amount plus ISO 4217 currency code through providers
  and models. `MoneyFormatter` is the only formatting/conversion seam.
- Raw SwiftUI `Text` accessibility labels need explicit `.accessibilityLabel`
  because the CLT toolchain lacks the SwiftUI string-catalog macros.
- `@Observable` works locally; `@StateObject`/`@State` with newer macro-based
  property wrappers do not under the CLT toolchain. Use `@ObservedObject` for
  `ObservableObject` types in views.

## Architecture pointers

- `NenpiCore/HTTPClient.swift` — 15 s timeout, no retries, status mapping
  (200..<300 ok, 401/403 unauthorized, other server code, decode failures).
- `NenpiCore/CommandCodeProvider.swift` + `CommandCodeMapper.swift` +
  `CommandCodePlans.swift` — `/v1/...` routes are internal CLI endpoints and
  may change; keep them isolated here.
- `NenpiCore/OpenCodeProvider.swift` — direct remote call to
  `opencode.ai/inference/go/v1/usage`; never read OpenCode's local database, local
  API or console cookies.
- `NenpiCore/DeepSeekProvider.swift` + `DeepSeekRateSchedule.swift` — prepaid
  balance from `api.deepseek.com/user/balance` and the UTC peak/off-peak
  schedule; no token price tables or usage history. Disabled by default.
- `NenpiCore/Credentials.swift` — Keychain, environment and auth-file
  resolution.
- `NenpiCore/UsageStore.swift` - per-provider refresh, stale/error handling,
  60 s stale rule; `UsageSummary.swift` - footer counts; `UsageHistory.swift` -
  local daily Command Code history.
- `NenpiCore/UsagePresentation.swift` - shared display values, footer text
  and presentation helpers for the popover and widgets.
- `NenpiCore/WidgetSupport.swift` - widget shared settings, published widget
  state and shared-file store, provider chooser and widget helpers.
- `Nenpi/PopoverView.swift`, `ProviderCardView.swift`, `UsageRowView.swift`,
  `ProviderDetailsView.swift` - popover cards, percentage-only display toggle
  and details rows; `StatusItemController.swift` - status item, timer while
  open, adaptive popover height and dashboards menu.
- `NenpiWidget/WidgetMain.swift` + `WidgetViews.swift` - WidgetKit bundle
  (Cards, Focus, Rings, Dense), timelines, provider picker and compact widget
  UI. The entry point is `_NSExtensionMain` via `Package.swift` linker settings;
  widgets render the host-published `/Users/Shared/Nenpi/widget-state.json`
  and perform no Keychain or provider network reads.
- `Nenpi/AppDelegate.swift` - app lifecycle, `nenpi://show` URL handler and
  `WidgetCenter.reloadAllTimelines()`.
- `Nenpi/NotificationController.swift` + `NenpiCore/LimitAlertTracker.swift` -
  opt-in limit notifications and background refresh.
- `Nenpi/UsageView.swift` + `UsageViewModel.swift` - Usage window with Command
  Code history and OpenCode usage exports.
- `Nenpi/SettingsView.swift`, `SettingsWindowController.swift`,
  `LaunchAtLogin.swift` — settings window and `SMAppService` login item.

## Android app (Phase 1)

`apps/android` is a standalone Gradle project. The app module lives under
`apps/android/app/src/main/java/dev/mojoaar/nenpi/`: domain models and
DeepSeek rate schedule, provider HTTP clients and mappers, snapshot cache,
DataStore settings, Keystore secret store, Compose UI, Glance widgets, and
WorkManager refresh. Phase 1 covers Dashboard, Providers/keys, Settings and
four widgets (Cards, Focus, Rings, Dense); Phase 2 adds daily DeepSeek chat.

## Design docs

- Design: `docs/superpowers/specs/2026-12-23-nenpi-design.md`.
- Provider spec: `docs/providers.md`.
- Brand: `docs/brand.md`.
