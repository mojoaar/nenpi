# Google Play Data safety worksheet - Nenpi Android

Last updated: 2026-12-27

- App: Nenpi (`dev.mojoaar.nenpi`)
- Privacy policy: https://nenpi.johansen.foo/privacy/
- In-app link: Settings > About > Privacy
- Use this sheet for Play Console > App content > Data safety. Re-check the current Play Console wording and categories at submission. Answers must match the public privacy policy.

## App summary

- Nenpi is a local-first dashboard for Command Code, OpenCode Go, and DeepSeek API usage and balances.
- There is no Nenpi account system and no developer-operated backend that receives provider keys or usage data.
- The app sends provider API keys and requests directly over HTTPS to the provider the user enables. Those providers return account, usage, billing, workspace, and balance data, which is displayed locally.
- API keys are encrypted at rest with Android Keystore (AES-GCM) in private app storage. Keys are encrypted in transit with HTTPS.
- The app has no third-party analytics, advertising, or crash-reporting SDK.
- The website uses Umami analytics with Do Not Track. Website analytics is separate from the Android app and is disclosed in the privacy policy.

## Data flows for Data safety

| Data | Where it goes | Purpose | User control |
| --- | --- | --- | --- |
| Provider API keys (Command Code, OpenCode Go, DeepSeek) | Sent directly over HTTPS to the matching provider API endpoint | Authenticate the user's own provider account so the app can show usage and balances | Keys are entered by the user, stored encrypted on device, and can be removed in Providers |
| Provider account, usage, billing, workspace, and balance responses | Received from the matching provider and shown on device; not sent to the developer | Core app functionality: dashboard, widgets, forecasts, limit alerts | Remove a provider key, disable a provider, or clear app storage |
| Local settings, encrypted keys, cached usage snapshots, and limit-alert state | Stored only on the device in private app storage | App settings, offline display, widgets, and alert tracking | Clear app storage or uninstall the app |
| Notification permission | Android system permission | Opt-in limit and reset notifications | Toggle off in the app or revoke in system settings |

Android permissions declared: `INTERNET`, `ACCESS_NETWORK_STATE`, and `POST_NOTIFICATIONS`. App data is excluded from Android cloud backup and device transfer (`allowBackup=false` and `data_extraction_rules`).

## Suggested Data safety guidance

- **Do not answer "No data collected."** Provider API keys and requests leave the device to third-party provider endpoints. The developer does not receive them, but Play's current Data safety definitions still need to be applied carefully.
- Data is sent only to the configured third-party providers for app functionality. It is not used for advertising, analytics, profiling, or sold to anyone.
- Mark data as encrypted in transit (HTTPS).
- No developer-held account or server data exists. Users can delete local data by clearing app storage or uninstalling the app. There is no account-creation flow and therefore no account deletion request flow.
- Confirm the final Play data-type selections in the Play Console form, especially how the current taxonomy classifies provider API credentials, provider account identifiers, and provider usage/billing data. Keep those selections consistent with the privacy policy.
- Website Umami analytics is not part of the Android app's Data safety answers. Mentioning the website separately in the privacy policy is intentional.

## Privacy policy checklist

- [x] Public, non-geofenced URL: https://nenpi.johansen.foo/privacy/
- [x] Clearly labeled "Privacy Policy"
- [x] App and developer name: Nenpi / Morten Johansen
- [x] Privacy contact: https://github.com/mojoaar/nenpi/issues and https://johansen.foo
- [x] Data types accessed, used, and shared
- [x] Parties data is shared with (Command Code, OpenCode, DeepSeek; website Umami for the website)
- [x] Security and encryption
- [x] Retention and deletion
- [x] In-app link: Settings > About > Privacy
- [ ] Paste privacy policy URL in Play Console at submission
