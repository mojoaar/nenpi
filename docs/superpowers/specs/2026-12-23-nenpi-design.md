# Nenpi — Design

Date: 2026-12-23
Status: draft for approval

## Intent and why

Nenpi (燃費, "fuel efficiency / burn rate") is a macOS menu-bar app that lets a developer glance at how fast they are burning through their AI coding-tool plans while working in the OpenCode TUI. It must feel like a first-class macOS utility — the user's stated bar is that bad UI would make the app unusable. It must work without OpenCode or any other local service running, because the user wants to check usage while OpenCode is closed.

The first two providers are the ones the user pays for:

- **Command Code** (plan GOAT, also Go / Pro / Max / etc.)
- **OpenCode Go** (the "zen" subscription)

The design keeps support for more providers and for a Linux tray app open, but only those two and only macOS are in scope for the first release.

## Goals

- One plain menu-bar icon. Clicking it opens a popover in the style of the macOS battery menu: one card per configured provider, one row per usage window, thin progress bars, and reset times.
- Works from stored API credentials only — no dependency on a running OpenCode process or its local API.
- Accurate to the minute when opened, with a clear "last updated" stamp, manual refresh, and honest error/stale states.
- Native macOS look and feel: Swift + SwiftUI, AppKit status item + popover, template menu-bar icon, system colours, light and dark mode.
- English and Danish from day one; ISO dates and 24-hour clock in both.
- Money shown through a currency-formatting layer so currency conversion can be added later without touching providers.
- Same GitHub repository will host macOS and later Linux apps, with Semantic Versioning and an auto-generated kebab-case Conventional-Commit changelog, released the way the `kilder` repo does it.
- Repository layout makes Linux a small sibling app, not a fork.

## Non-goals (first release)

- No Linux app yet (expected within roughly two months; repo and shared files must be ready for it).
- No currency conversion yet (only the seam for it).
- No iOS app, no widgets, no notifications, no history charts, no spend forecasting.
- No browser-extension or cookie-based scraping of OpenCode's console.
- No multi-account support, no team aggregation.
- No Sparkle/auto-update, no App Store distribution.

## Anti-goals

- A web/Electron/Tauri shell on macOS; a dashboard window; a menu-bar text readout; custom-coloured menu-bar icon; heavy chrome in the popover.
- A provider seam so generic that the two known providers become unreadable.
- Depending on OpenCode's local `opencode.db` or background server.

## Decisions the user made

- macOS app in **Swift + SwiftUI** first.
- Same GitHub repo for both apps, releases in that repo; **SemVer**, **CHANGELOG.md**, and **release-please** + Conventional Commits, mirroring `/Volumes/extdev/private/kilder` (its `AGENTS.md`, `release-please-config.json`, `.github/workflows/release-please.yml`, `release.yml`).
- **i18n**: English and Danish first.
- **ISO dates and 24-hour clock** in both languages (`2026-12-23`, `14:30`, `2026-12-27 11:10`).
- Keep **currency conversion** in mind for later.
- Provider data comes from remote APIs directly, using API keys; the user will create a fresh OpenCode API key when needed.
- Menu bar shows an **icon only**; clicking opens the popover. Icon stays the same regardless of usage state (plain).
- Popover layout: **Option A — battery-style rows** (selected in mockup review).
- Menu-bar icon: **Option C — solid flame silhouette**, monochrome template (selected in mockup review).
- Marketing/brand icon: **Option C — Petrol blue squircle** (deep petrol-blue gradient, golden-orange flame with cut-out inner flame) for the web page, README, favicon and social preview (selected in mockup review).
- Layout must be Linux-ready.

## My calls (low-stakes; change them if you disagree)

- **Polling**: fetch at launch and when the popover opens if cached data is older than 60 s; refresh button in the popover header; while the popover stays open, refresh every 60 s. No background polling while closed. This keeps API traffic low because the menu-bar icon shows no values.
- **Command Code credentials**: read `~/.commandcode/auth.json` (`apiKey`, plus `userId`/`userName`/`keyName`) or `COMMAND_CODE_API_KEY`; Settings shows whether a key was found and allows an override stored in Keychain.
- **OpenCode credentials**: key entered in Settings, stored in macOS Keychain (never in UserDefaults or the repo).
- **Settings window** (small, separate, opened from popover footer): per-provider enabled toggle + key field, language (System / English / Dansk), launch at login.
- **Provider order**: fixed — Command Code, OpenCode Go — using configured providers only.
- **Missing/invalid key**: the provider card still renders with an inline error row and a "Open Settings…" button; no data is invented.
- **App identity**: name `Nenpi`, bundle id `dev.mojoaar.nenpi`, repo `mojoaar/nenpi` (create if absent), built as a regular `.app` via SwiftPM + bundling script (no `.xcodeproj`).
- **Popover width**: ~352 pt, card-based, rounded 11 pt cards on a translucent popover material.
- **Platform target**: macOS 14 Sonoma minimum (`@Observable`, current SwiftUI/AppKit APIs), universal binary (arm64 + x86_64).
- **No disk cache in v1**: last-known usage lives for the current run only; if the app is relaunched and the network is down, the provider shows its error state. (Simplest correct behaviour; a small JSON cache can be added later without changing the model.)
- **Command Code plan pool**: caps and credit amounts always come from the API. The `planId` pool table is only used to compute the monthly "of $X" denominator when `planId` is known and `subscriptions` does not already give an amount; Pro defaults to 30 unless `subscriptions` says otherwise, and unknown plans show remaining credits without an "of $X". The captured live-shape credits response becomes a test fixture (amounts are in USD/dollars as returned).
- **Distribution and signing**: binaries attached to GitHub Releases only (no App Store, no Sparkle). Built ad-hoc signed in CI; the README documents first launch of a quarantined download (System Settings → Privacy & Security → Open Anyway, or `xattr -d com.apple.quarantine /Applications/Nenpi.app`). Notarization/Developer ID is left as a later switch if an Apple Developer account is added — the release workflow just needs signing secrets.

## Constraints and environment

- macOS arm64, Swift 6.4.4, full Xcode installed; cargo/rustc, Go, Node also available. `zsh`.
- Empty project directory: `/Volumes/extdev/private/nenpi` (not yet a git repo).
- Repository lives on a macOS external volume — expect `._*` AppleDouble files; `.gitignore` and clean scripts must handle them (kilder has this trap documented).
- Command Code `/alpha/...` routes are internal CLI billing endpoints and may change; isolate them per provider so they can be fixed in one place.

## Repository layout (Linux-ready)

```
nenpi/
  apps/
    macos/                    # SwiftPM package + app bundle script
      Package.swift
      Sources/Nenpi/...
      Tests/NenpiTests/...
      scripts/build-app.sh
      Resources/Info.plist
    linux/                    # placeholder (README) for the later tray app
  shared/
    locales/en.json           # shared UI strings (parity-tested)
    locales/da.json
  docs/
    providers.md              # URL + field mapping spec for every provider
    superpowers/specs/...     # this design once approved
  .github/workflows/
    ci.yml
    release-please.yml
    release.yml
  release-please-config.json
  .release-please-manifest.json
  version.txt                 # single source of app version
  CHANGELOG.md                # generated; never hand-edited
  AGENTS.md
  README.md
```

- The provider spec in `docs/providers.md` describes plain HTTPS requests and JSON fields, with no Swift types, so a Linux implementation can be written from it alone.
- Locale files are plain JSON key→string maps; macOS loads them into a `Localization` type. A parity test asserts identical key sets.

## Architecture (macOS)

- **SwiftPM executable target `Nenpi`**, assembled into `Nenpi.app` by `scripts/build-app.sh` (Info.plist with `LSUIElement=true`, version injected from `version.txt`, universal `arm64`+`x86_64`, ad-hoc signed, zipped for release). No Xcode project.
- **App shell**: `NSApplicationDelegate` owning an `NSStatusItem` with a template `NSImage` of the flame icon (drawn as vector PDF/SVG-derived asset) and an `NSPopover` hosting the SwiftUI popover via `NSHostingController`. Clicking the status item toggles the popover; `NSPopover.behavior = .transient` gives click-outside dismissal.
- **State**: one `@Observable` (or `ObservableObject`) `UsageStore` holding per-provider snapshots (`ProviderSnapshot`: provider id, plan name, account name, `[UsageWindow]`, credits info, last updated, state). Each provider refresh is independent; a failing provider does not blank the other.
- **Models** (platform-neutral shapes):
  - `UsageWindow`: `id`, localized label key (`fiveHour`, `weekly`, `monthly`, `rolling`), `kind` (money or percent), used/cap or percent, `resetAt: Date?`, `exceeded/limited` flag.
  - `Money`: `amount: Decimal`, `currency: String` (ISO 4217). Cap amounts likewise.
  - `ProviderSnapshot.state`: `.ok`, `.stale(errorKey, lastSuccess)`, `.missingCredentials`, `.failed(errorKey)`.
- **Providers**: `protocol UsageProvider` with `id`, `displayNameKey`, `fetch(credentials) async throws -> ProviderSnapshot`-style result. Two implementations:
  - `CommandCodeProvider`: `GET https://api.commandcode.ai/alpha/billing/credits` (and `/alpha/whoami?limits=1` / `/alpha/billing/subscriptions` for account/plan/org id when available) with `Authorization: Bearer <key>`. Maps `windowLimits.fiveHour` / `weekly` (`used`, `cap`, `exceeded`, `resetAt` ms) and credits (`monthlyCredits` remaining vs plan pool from `planId` table: Go 10, GOAT 70, Pro 30/80, Provider 15, Max 150, Ultra 300, Teams Pro 40 — actual caps always come from API). Add `orgId` query param when account belongs to an org. Failures on optional metadata calls must not break the credits call.
  - `OpenCodeProvider`: `GET https://opencode.ai/zen/go/v1/usage` with `Authorization: Bearer <key>` and `x-opencode-org-id` when known; maps `usage.rolling` / `weekly` / `monthly` percent, `limited`, `resetsAt` ms. Exact response shape must be confirmed with the user's fresh key before implementing the parser; the CLI's own local `/api/experimental/usage/limits` output (`go.rolling/weekly/monthly` with `percent`, `limited`, `resetsAt`) is the reference shape. Do not call the local service at runtime.
  - HTTP layer with short timeouts (e.g. 15 s), no automatic retries beyond one, and readable error categories (`unauthorized`, `decode`, `network`, `server`).
- **Formatting** (single `Formatters` layer):
  - Dates: ISO `yyyy-MM-dd`; times: 24-hour `HH:mm`; combined `yyyy-MM-dd HH:mm`. Never locale default formats.
  - Percent: integer `%`.
  - Money: from `Money` via a `CurrencyFormatter` that currently renders `$14.19` using the currency's symbol and two decimals, and is the single place a future exchange-rate converter hooks in.
  - Numbers use tabular figures in the popover.
- **Localization**: keys resolved through `Localization.t(key:locale)` backed by `shared/locales/*.json`, with `System` following the macOS preferred language and an explicit English/Dansk picker in Settings.
- **Settings**: persisted in `UserDefaults` (enabled providers, language, launch-at-login) and Keychain (OpenCode key, optional Command Code override). Launch at login via `SMAppService.mainApp`.

## Popover UI (Option A, chosen)

- Roughly 352 pt wide, popover material; header: small app glyph (flame), **Nenpi**, right-aligned `Updated HH:mm`, refresh icon button; divider.
- One card per enabled provider:
  - Top line: provider name, plan pill (e.g. GOAT / Go), optional account/workspace name right-aligned muted.
  - Rows (one per window): left label; right `$14.19 of $14.00` (Command Code) or `99%` (OpenCode); thin 5 pt rounded bar (green → amber near cap → red when reached/exceeded, fill clamped at 100%); footer line with percent when money, and `resets 2026-12-27 11:10` (or `resets 19:40` when the reset is today, still 24h). Exceeded/limited rows turn footer red and say "Limit reached" / "Almost at limit" at ≥90%.
  - Command Code monthly row shows monthly credits used of plan pool, percent, dollars left, reset at billing period reset when available.
- Footer: status dot and summary ("All clear" / "1 limit reached" / "1 provider couldn't refresh"), spacer, `Settings…`.
- States: loading shimmer/placeholder on first fetch; stale shows last data + muted "couldn't refresh at HH:mm"; missing key shows short message + button; error card keeps the layout stable (no jumping heights).
- Accessibility: bars have accessibility labels with full values; status item has an accessibility title; keyboard focusable refresh/settings buttons; respects Reduce Transparency and Increase Contrast.
- Light and dark mode both through semantic system colours; no hard-coded greys in the final implementation.

## Menu bar icon (Option C, chosen)

- Solid flame silhouette, 18 pt template image (`isTemplate = true`), monochrome, never changes colour or shape with usage state.
- Asset is a vector PDF/SVG with clean edges at 1x/2x; final polish happens in the implementation with visual check at true menu-bar size on light and dark menu bars.

## Branding and marketing assets

- **Name and meaning**: **Nenpi (燃費)** — Japanese for "fuel efficiency / burn rate" (燃 = burn, 費 = cost/expense). Pronounced "nen-pee". The name is short, punchy, and has a very Japanese-dev-native feel; it is both the product name and the concept. The web page, README and marketing copy must explain this meaning explicitly — the one-line brand descriptor is `Nenpi (燃費) — "fuel efficiency / burn rate."` and should appear near the top of those surfaces. Romanized `Nenpi` is the canonical spelling; `燃費` is paired with it as the mark/descriptor, not used alone.
- **Voice and tone**: short, punchy, developer-native; no corporate filler, no exclamation marks, no hype adjectives. Explain things in one clean line and move on. English and Danish copy follow the same character.
- **Brand guidelines**: `docs/brand.md` records the mark (flame silhouette on the petrol-blue squircle), colours, clear space/minimum size, light/dark use, the menu-bar template icon, name usage and voice, plus what not to do (don't recolour the flame, don't set the menu-bar icon on a coloured squircle, don't translate or transliterate the name). The web page (future) follows this document.

- **Brand mark**: the same flame silhouette as the menu bar icon, set on a deep petrol-blue squircle with a golden-orange gradient flame (Option C). Source is one vector master (`shared/branding/nenpi-mark.svg`, 1024 grid) plus its export script or derived outputs.
- Exports kept in the repo: `shared/branding/nenpi-mark.svg` (master), `nenpi-mark-512.png` / `nenpi-mark-1024.png`, `favicon.ico` or 32/64 px PNGs, `wordmark.svg`/lockup for README and web header, and `social-preview.png` (1280×640) for GitHub/web.
- The macOS `.app` bundle icon (`AppIcon.icns`) is generated from the same mark; a dedicated simpler app icon can replace it later without touching the brand mark.
- Web page itself (landing page) is out of scope for the first implementation; the assets and README are in scope.

## Release, versioning and CI (mirrors kilder)

- Monorepo-style SemVer, single version in `version.txt`; release-please config `release-type: "simple"` with `version.txt` as the extra/version file, `include-component-in-tag: false`, tags `vX.Y.Z`, `CHANGELOG.md` maintained by release-please (never hand-edited). Work lands as small scoped Conventional Commits (`feat(popover): ...`, `fix(opencode): ...`).
- `.github/workflows/release-please.yml`: on push to `main`, runs `googleapis/release-please-action@v4`; when a release is created, explicitly dispatches `release.yml` with the tag (GITHUB_TOKEN-created tags don't trigger workflows).
- `.github/workflows/release.yml`: on `v*` tags and `workflow_dispatch` with tag input; macOS runner builds the universal app via `scripts/build-app.sh`, zips it, attaches `Nenpi-<version>.zip` to the GitHub release, builds from the tag. Linux job added later in the same workflow.
- `.github/workflows/ci.yml`: on main pushes and PRs — swift build + swift test on macOS.
- AGENTS.md notes the AppleDouble cleanup, release rules, and run commands.

## Testing

- Unit tests for: Command Code response mapping (use the live-shape fixture captured 2026-12-23), OpenCode response mapping (fixture added once the fresh key confirms shape), percent/limit/status classification, ISO/24h and money formatting, i18n key parity, currency formatter.
- Manual checklist: menu bar icon in light/dark, popover open/close and click-outside, stale/error/missing-key states, launch at login toggle, language switch.
- CI runs build + tests on macOS.

## Linux readiness

- `apps/linux/` exists with a short README describing the planned tray app; no code yet.
- `docs/providers.md`, `shared/locales/*.json`, and the formatting rules (ISO date, 24h, money-with-currency-code) are the portable contract. A Linux implementation (Rust/GTK or Go) reads the same spec and locale files.

## Open items to confirm during implementation

- OpenCode `/zen/go/v1/usage` response shape and whether `x-opencode-org-id` is required, once the user creates a fresh API key.
- Whether `/alpha/billing/subscriptions` and `/alpha/whoami` add useful plan/account metadata without extra failure modes; drop optional calls if flaky.
- Exact billing-period reset for Command Code monthly credits (from subscriptions response if available; otherwise omit reset line for that row).
