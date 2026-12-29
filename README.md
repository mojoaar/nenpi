<p align="center">
  <img src="shared/branding/nenpi-mark-512.png" width="112" height="112" alt="Nenpi mark">
  <br>
  <a href='https://nenpi.en.uptodown.com/mac' title='Download Nenpi for macOS'>
    <img src='https://stc.utdstc.com/img/mediakit/download-gio-small.png' alt='Download Nenpi for macOS'>
  </a>
  <a href='https://nenpi.en.uptodown.com/android' title='Download Nenpi for Android'>
    <img src='https://stc.utdstc.com/img/mediakit/download-aao-small.png' alt='Download Nenpi for Android'>
  </a>
</p>

# Nenpi (燃費)

Nenpi (燃費) — "fuel efficiency / burn rate."

燃 = burn, 費 = cost/expense. Pronounced "nen-pee". It is the product and the
concept: a menu-bar glance at how fast your AI coding plans are burning.

Nenpi lives in the macOS menu bar as one plain flame icon. Left-click it for a
popover with your providers' usage; right-click it for Settings… and Quit
Nenpi. It also ships desktop and Notification Center widgets in the same four
styles, plus a native Android companion with the same usage dashboard and four
Glance widgets. It reads the remote APIs directly from stored credentials, so
it works whether or not OpenCode is running.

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
Material 3, Glance widgets, WorkManager, Android Keystore). It supports
Command Code, OpenCode Go, and DeepSeek API with the same Cards, Focus, Rings,
and Dense display styles, four Glance widgets (Nenpi Cards, Nenpi Focus, Nenpi
Rings, Nenpi Dense), burn-rate forecasts, a status summary footer,
OpenCode org spend limits, provider dashboard links, configurable auto refresh
(Off, 15, 30, or 60 minutes), and opt-in limit notifications at 90%, 100%, and
reset. Pull to refresh, an optional refresh-on-open setting, Auto/Light/Dark
theme mode, 8 languages, a selectable theme and app icon palette (Petrol,
Purple, Yellow, Blue, Red, or Black), and solid, see-through, or no-background
widget backgrounds are included. Keys are entered in **Providers** and stored
on-device with Android Keystore; there is no macOS-to-Android credential sync.
Phase 1 covers usage and widgets, and a daily DeepSeek chat
with local history, archive, and delete is planned for Phase 2.

![Nenpi Android dashboard with Cards style and reset dates](docs/screenshots/android-dashboard.png)

![Nenpi Android limit notifications and settings](docs/screenshots/android-settings.png)

![Nenpi Focus Glance widget on Android showing Command Code, OpenCode Go, and DeepSeek API](docs/screenshots/android-widgets.png)

Install the release-signed APK from [GitHub Releases](https://github.com/mojoaar/nenpi/releases/tag/android-v0.8.1):

1. Download `Nenpi-android-<version>.apk`.
2. Allow installs from your browser, open the APK, and confirm installation.
3. Open Nenpi, enable providers and enter your API keys in **Providers**.

If an earlier debug-signed APK is installed, uninstall it first because Android
rejects the signature change. Uninstalling clears stored provider keys, so
enter them again after installing.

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
temp build root at `app/outputs/apk/debug/app-debug.apk`. Release builds need
the release signing environment variables documented in `AGENTS.md`; run
`./gradlew :app:assembleRelease` and copy the APK from
`app/outputs/apk/release/app-release.apk`.

## Install


### Android

Download `Nenpi-android-<version>.apk` from the
[Android release](https://github.com/mojoaar/nenpi/releases/tag/android-v0.8.1),
allow installs from your browser, and open it. The APK is release-signed; keys
stay on-device in Android Keystore and are not synced with macOS. Uninstall
older debug-signed builds before upgrading, then re-enter stored provider keys.

### macOS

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
Nenpi never writes keys to preferences, logs, disk fixtures or the shared
widget state. Widgets read only the host-published
`/Users/Shared/Nenpi/widget-state.json`, which contains settings and usage
cards without credentials; widgets do not access the Keychain.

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
from `apps/macos/version.txt` and `apps/android/version.txt`. Leave `umami.websiteId` empty to disable analytics.

## Repository layout

```text
apps/macos/        SwiftPM package, tests, app bundle script, resources
apps/android/      Kotlin, Jetpack Compose, Glance widgets, WorkManager, Keystore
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

Semantic Versioning from platform-specific `apps/macos/version.txt` and `apps/android/version.txt` files. Releases and each platform changelog
([macOS](apps/macos/CHANGELOG.md) and [Android](apps/android/CHANGELOG.md)) are
generated by release-please from Conventional Commits; never edit a platform
changelog by hand. The root [CHANGELOG.md](CHANGELOG.md) indexes both.

## License

MIT © 2026 Morten Johansen. See [LICENSE](LICENSE).

## Support

If Nenpi is useful to you, you can [buy me a coffee](https://www.buymeacoffee.com/mojoaar).
