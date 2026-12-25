<p align="center">
  <img src="shared/branding/nenpi-mark-512.png" width="112" height="112" alt="Nenpi mark">
</p>

# Nenpi (燃費)

Nenpi (燃費) — "fuel efficiency / burn rate."

燃 = burn, 費 = cost/expense. Pronounced "nen-pee". It is the product and the
concept: a menu-bar glance at how fast your AI coding plans are burning.

Nenpi lives in the macOS menu bar as one plain flame icon. Left-click it for a
popover with your providers' usage; right-click it for Settings… and Quit
Nenpi. It also ships desktop and Notification Center widgets in the same four
styles. It reads the remote APIs directly from stored credentials, so it works
whether or not OpenCode is running.

Providers: **Command Code** (Go, GOAT, Pro, Max, and other plans),
**OpenCode Go**, and **DeepSeek API** (prepaid balance, optional and disabled
by default).

## Display styles

Choose how the popover looks under **Display style** in Settings: **Cards**
(default), **Focus** (headline gauge for the tightest window), **Rings** (a
fuel gauge per window), or **Dense** (flat compact list). Every style keeps
the same values, reset times and error states, and follows light and dark mode.

![Nenpi display styles: Cards, Focus, Rings and Dense with DeepSeek API balance](docs/screenshots/display-styles.png)

## Widgets

Nenpi also ships four macOS widgets for the desktop and Notification Center:
**Nenpi Cards**, **Nenpi Focus**, **Nenpi Rings**, and **Nenpi Dense**. Add
each style separately from the widget gallery in small, medium, or large.

![Nenpi widgets in Cards, Focus, Rings, and Dense styles](docs/screenshots/widgets.png)

- Small Focus and Rings widgets can follow the most urgent provider
  automatically or pin a specific provider in the widget configuration.
- Small Cards and Dense widgets summarize all enabled providers; medium and
  large widgets show all enabled providers in that style.
- Widgets respect enabled providers, language, the percentage-only Command
  Code toggle, extra credits, countdown forecasts, and DeepSeek balance and
  rate details. Click a widget to open the Nenpi popover.
- Widget timelines refresh about every 15 minutes, use cached snapshots when
  a provider cannot refresh, and reload when app settings or credentials
  change.

## Android app

A native Android companion lives under `apps/android` (Kotlin, Jetpack Compose,
Material 3, Glance widgets, WorkManager, Android Keystore). Phase 1 includes
the usage dashboard, provider and key settings, and four Glance widgets
(Cards, Focus, Rings, Dense). A daily DeepSeek chat with local history,
archive, and delete is planned for Phase 2. It shares `shared/locales`,
`shared/branding`, and provider endpoint mappings with the macOS app; keys are
entered on-device and stored with Android Keystore. There is no
macOS-to-Android credential sync.

Build and test from `apps/android` with Android Studio's bundled JBR and an
Android SDK (on this machine Homebrew's command-line tools live at
`/opt/homebrew/share/android-commandlinetools`):

```sh
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME="/opt/homebrew/share/android-commandlinetools"
cd apps/android
./gradlew :app:testDebugUnitTest :app:assembleDebug
```

On this repo's exFAT volume, `settings.gradle.kts` redirects Gradle build
outputs to `java.io.tmpdir/nenpi-android-build` so AppleDouble `._*` files do
not break the Android resource parser. The debug APK is written under that
temp build root at `app/outputs/apk/debug/app-debug.apk`.

## Install


Requires macOS 14 Sonoma or later. The download is a universal app (Apple
silicon and Intel), ad-hoc signed, about
<!-- app-size:start -->3.3 MB<!-- app-size:end -->.

1. Download `Nenpi-<version>.zip` from [GitHub Releases](https://github.com/mojoaar/nenpi/releases).
2. Unzip it and move `Nenpi.app` to `/Applications`.
3. First launch: macOS Gatekeeper blocks ad-hoc signed downloads. Open
   **System Settings → Privacy & Security → Open Anyway**, or clear the
   quarantine flag:

   ```sh
   xattr -d com.apple.quarantine /Applications/Nenpi.app
   ```

## Credentials

Keys stay in the macOS Keychain, or in the Command Code CLI's own auth file.
Nenpi never writes keys to preferences, logs or disk fixtures. Widget
extensions can read only the login Keychain, so when Nenpi uses a credential
from the Command Code auth file or environment variables, the menu-bar app
mirrors it into a widget-only Keychain account under
`dev.mojoaar.nenpi.widget-shared`. Keychain entries take precedence, and the
mirror is refreshed with the source and cleared when it disappears.

- **Command Code** — Nenpi finds `~/.commandcode/auth.json` automatically if
  you use the Command Code CLI. It also reads `COMMAND_CODE_API_KEY` from the
  environment. Settings shows which source was found and accepts an override
  key stored in the Keychain.
- **OpenCode Go** — create an API key in OpenCode and paste it into Settings.
  It is stored in the Keychain under service `dev.mojoaar.nenpi`. If your
  account belongs to an organization, the optional organization id belongs in
  Keychain account `openCodeGo.orgID` and is sent as `x-opencode-org-id`.
- **DeepSeek API** - disabled by default. Enable it and paste an API key into
  Settings, or set `DEEPSEEK_API_KEY`. A Settings key is stored in the Keychain
  under account `deepSeek`.

Open **Settings…** from the popover footer, or right-click the menu-bar icon,
to manage keys, enable or disable providers, choose the popover display style
(Cards by default, plus Focus, Rings and Dense), pick the language, or turn on
launch at login. The same right-click menu opens the Usage window and provider
dashboards, and can quit Nenpi. Display options include **Show dollar amounts
(Command Code)** (on by default; off shows Command Code percentages only),
extra credits, and countdown forecasts.

### Behaviour

- Refreshes at launch, on opening the popover if data is older than 60
  seconds, every 60 seconds while the popover stays open, and on the refresh
  button.
- Widgets refresh on their own WidgetKit timelines and reload when display
  settings, enabled providers, or credentials change. They use the same cached
  snapshots and show missing-key, stale, and error states when a provider
  cannot refresh.
- Optional **Limit notifications** refresh about every 15 minutes while Nenpi
  is running, warn at 90%, notify at 100%, and schedule reset notifications.
  Off by default.
- The **Usage** window shows Command Code daily spend history and current-period
  totals, plus OpenCode usage exports with model breakdowns when the key has
  export access.
- DeepSeek shows prepaid USD and CNY balances with no progress bar, and a live
  peak/off-peak pricing indicator for weekdays `01:00-04:00` and `06:00-10:00`
  UTC. It has no Usage history or charts; Chinese public holidays are
  treated as off-peak in the schedule note but are not tracked by the app.
- Latest snapshots and 90 days of Command Code daily spend history are cached
  on disk; no credentials are stored there.
- A failed refresh keeps the last good data and marks the card stale.
- Missing keys and errors keep the card layout and say what happened.

## Language and dates

English, Danish, German, Spanish, French, Italian, Swedish and Norwegian
(Bokmål), switchable in Settings or following the system language. Dates are
ISO `yyyy-MM-dd`, times are 24-hour `HH:mm`, in every language. Money is
displayed through a currency-formatting seam so conversion can be added later
without touching providers.

## Build and test

```sh
swift test --package-path apps/macos
bash apps/macos/scripts/build-app.sh
```

The second command builds a universal release and writes
`dist/Nenpi-<version>.zip` plus `dist/Nenpi.app`, including the `NenpiWidget`
app extension and its App Intents metadata. Tests use Swift Testing.

## Landing page

The static landing page lives in `site/` and is served directly by Caddy. Set
the public URL and Umami analytics in `site/config.json`, then run:

```sh
python3 scripts/site-config.py
```

The script updates the canonical and social URLs, `sitemap.xml`, and
`robots.txt`, and syncs the header version pill and JSON-LD `softwareVersion`
from `version.txt`. Leave `umami.websiteId` empty to disable analytics.

## Repository layout

```text
apps/macos/        SwiftPM package, tests, app bundle script, resources
apps/linux/        placeholder for the later tray app
shared/locales/    UI strings per locale (parity-tested)
shared/branding/   SVG masters, PNG exports, favicon, social preview
site/              static landing page (zero dependencies, served by Caddy)
docs/screenshots/  README showcase images
docs/providers.md  portable provider and formatting spec
docs/brand.md      mark, colours, clear space, voice and usage rules
scripts/           branding export and site config scripts
```

The same repository will host the Linux tray app as a small sibling that
reuses `shared/locales` and `docs/providers.md`. It is not a fork.

## Documentation

- [Provider spec](docs/providers.md) — endpoints, field mappings, credential
  sources, refresh policy and error categories.
- [Brand guidelines](docs/brand.md) — mark, colours, voice and usage rules.
- [Design](docs/superpowers/specs/2026-12-23-nenpi-design.md) — the decisions
  behind version 0.1.0.

## Versioning

Semantic Versioning from `version.txt`. Releases and `CHANGELOG.md` are
generated by release-please from Conventional Commits; never edit the changelog
by hand.

## License

MIT © 2026 Morten Johansen. See [LICENSE](LICENSE).

## Support

If Nenpi is useful to you, you can [buy me a coffee](https://www.buymeacoffee.com/mojoaar).
