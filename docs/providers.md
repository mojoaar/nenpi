# Nenpi Provider Spec

Portable contract for every Nenpi client (macOS and Android today, Linux tray app later).
It describes plain HTTPS requests, JSON fields, credential sources, display
rules and error categories. A Rust/GTK or Go port should be implementable from
this file alone, plus `shared/locales/*.json`.

## Shared model

A **provider** produces one snapshot:

| Field | Meaning |
| --- | --- |
| provider id | `commandCode`, `openCodeGo` or `deepSeek`; fixed display order: Command Code, OpenCode Go, then DeepSeek |
| plan name | optional badge text (for example `GOAT`, `Go`) |
| account name | optional muted text (username, email or workspace) |
| windows | ordered list of usage windows, at least one |
| updated at | timestamp of the successful fetch |

A **usage window** has:

| Field | Meaning |
| --- | --- |
| id | `rolling`, `fiveHour`, `weekly`, `monthly`, `balanceUSD` or `balanceCNY` (label key `window.<id>`) |
| value | money used/cap, percent points, or remaining credits |
| reset at | optional epoch timestamp |
| is limited | true when the provider says the cap is reached |

Money is always a decimal amount plus an ISO 4217 currency code (`USD`, or
`CNY` for DeepSeek balances). Never store money as a float. The formatter is
the single seam where a future exchange-rate converter hooks in; providers
always return the original amount and currency. DeepSeek balances are never
converted.

### Display and formatting

- Dates: ISO `yyyy-MM-dd`; times: 24-hour `HH:mm`; combined date and time:
  `yyyy-MM-dd HH:mm`. Never locale-default date formats.
- A reset time on the same local calendar day as now renders as `HH:mm`;
  otherwise as `yyyy-MM-dd HH:mm`.
- Usage percent values floor to whole integers with `%` (for example `99.6%` renders as `99%`, never `100%` before the limit is reached); non-usage percentages such as usage-history success rate round normally.
- Money renders with the currency symbol and two decimals (for example
  `$14.19`).
- Money rows show `<used> of <cap>`; when a cap is absent, show remaining
  credits as `<amount> left` with no bar. A money row with a cap also shows
  its remaining amount in the footer. Balance-only rows (DeepSeek) use this
  no-bar form; `is_available: false` shows a warning and is not counted as a
  quota limit reached.
- Percent rows show `<percent>%`; their footer shows the reset time only.
- Bar fill: money `used / cap`, percent `percent / 100`, clamped to 0...1.
- Level: `reached` when `isLimited` is true or fill is at least 1; `warning`
  when fill is at least 0.9; otherwise `normal`. Bars are green for normal,
  amber for warning and red for reached. The footer begins with `Limit reached`
  for reached rows or `Almost at limit` for warning rows. Money rows with a cap
  also include the floored percent (for example `99%`, or `101%` when over cap) and, when known, the
  remaining amount (`$55.81 left`). Footer pieces are joined with ` · `.
- Status summary counts exceeded windows (`limitsReached`) and cards that are
  stale, failed or missing credentials (`providersNotRefreshing`); the footer
  picks `status.allClear`, `status.limitReached`, `status.providerIssue` or
  `status.both` with those counts.
- Missing data is never invented: a missing key, failed fetch or undecodable
  response shows an error state, not zeros.

### Refresh policy

- Fetch all enabled providers at app launch.
- Opening the popover refreshes when the last attempt is older than 60 seconds,
  or when a stored window's reset time has already passed (at most once every
  5 seconds so a failing API is not hammered on repeated opens).
- While the popover stays open, refresh every 60 seconds. Closing it stops
  polling. With Limit notifications enabled, a background refresh runs about
  every 15 minutes while Nenpi is running; otherwise there is no background
  polling while closed.
- The popover header has a manual refresh button and shows `Updated HH:mm` for
  the newest successful snapshot. The button is disabled and shows a progress
  indicator while a refresh is in flight.
- A failed refresh keeps the last successful snapshot and marks the card stale
  (`couldn't refresh at HH:mm`). With no snapshot, the card shows the error.
- Enabled providers fetch concurrently, and Command Code fetches credits and
  subscriptions in parallel once account metadata has resolved.
- Successful snapshots are cached on disk without credentials (macOS:
  `~/Library/Application Support/Nenpi/cache.json`). On launch, cached
  snapshots for enabled providers appear immediately while a fresh fetch runs.
  Removing a key or disabling a provider removes its cached snapshot.
- HTTP timeout is 15 seconds with no automatic retries; each provider refreshes
  independently.

## Error categories

| Category | Trigger | Locale key |
| --- | --- | --- |
| unauthorized | HTTP 401 | `error.unauthorized` |
| forbidden | HTTP 403 | `error.forbidden` |
| network | transport or timeout failure | `error.network` |
| server | any other non-2xx status | `error.server` |
| decode | malformed/empty response, or no usable windows | `error.decode` |
| missing credentials | no API key resolved | `error.missingCredentials` |
| keychain denied | keychain read was denied, cancelled or unavailable | `error.keychainDenied` |
| unknown | anything else | `error.unknown` |

Cards in the `missingCredentials` state show `state.missingKey` and an
`Open Settings…` button. Unauthorized, forbidden and Keychain-denied cards also
offer `Open Settings…`. A Keychain denial keeps any existing snapshot as stale
rather than clearing it.
Optional Command Code metadata failures never fail the provider; only the
credits request is required.

## Credentials

Secrets live in the OS keychain (macOS service `dev.mojoaar.nenpi`; Android Keystore AES-GCM backed `nenpi_secrets`), in an
environment variable on desktop, or in an existing CLI auth file on desktop. Android reads only keys entered in the app and never reads environment variables or CLI auth files. Never write keys to
plain preferences, logs, fixtures, the repository, or chat.

### Command Code

Precedence:

1. Keychain override, service `dev.mojoaar.nenpi`, account `commandCode`.
2. Environment variable `COMMAND_CODE_API_KEY`.
3. `~/.commandcode/auth.json`, field `apiKey` (the Command Code CLI's file).

Settings shows which source was found and lets the user save or remove the
keychain override. An optional organization id can come from the provider's
metadata response.

### OpenCode Go

Key from Keychain, service `dev.mojoaar.nenpi`, account `openCodeGo`. An
optional organization id lives in the same service under account
`openCodeGo.orgID`; when present it is sent as `x-opencode-org-id`. Settings
lets the user save or clear this organization id. Removing the API key also
deletes `openCodeGo.orgID`. There is no environment or file fallback. Nenpi
never reads OpenCode's local database, local API or console cookies.

### DeepSeek API

Precedence:

1. Keychain, service `dev.mojoaar.nenpi`, account `deepSeek` (set in Settings).
2. Environment variable `DEEPSEEK_API_KEY`.

There is no auth-file fallback. The provider defaults disabled for existing
users, so it only appears once enabled in Settings or given a key.

### Widgets

Widget extensions are sandboxed and do not access the Keychain or provider
APIs. The host app publishes widget settings and provider cards to
`/Users/Shared/Nenpi/widget-state.json` (versioned JSON, directory `0700`).
The widget entitlement allows read-only access to that single file, and the
file never contains credentials or organization IDs. The host updates the file
on settings changes and snapshot refreshes, then asks WidgetKit to reload
timelines. Widgets render the published state and fall back to defaults and
sample data when the file is missing or unreadable.

## Command Code

Base URL: `https://api.commandcode.ai`. Every request is `GET` with
`Authorization: Bearer <apiKey>`. When the account belongs to an organization,
append the query parameter `orgId=<id>` to `/v1/billing/credits` and
`/v1/billing/subscriptions`. These `/v1/...` paths are the CLI's
internal billing routes and may change; keep them isolated in one provider
module.

### Required: credits

`GET /v1/billing/credits`

Live response shape captured 2026-12-23:

```json
{
  "credits": {
    "belowThreshold": false,
    "creditThreshold": 0,
    "monthlyCredits": 55.8062166663,
    "purchasedCredits": 0,
    "freeCredits": 0
  },
  "windowLimits": {
    "limited": true,
    "exceeded": "fiveHour",
    "fiveHour": {
      "used": 14.1937833337,
      "cap": 14,
      "exceeded": true,
      "resetAt": 1798041058097
    },
    "weekly": {
      "used": 14.1937833337,
      "cap": 35,
      "exceeded": false,
      "resetAt": 1798627858097
    }
  }
}
```

Field mapping:

- `windowLimits.fiveHour` -> window `fiveHour`, value money `used` of `cap`
  in USD, `isLimited = exceeded`, `resetAt` = epoch milliseconds / 1000
  (normalized below).
- `windowLimits.weekly` -> window `weekly`, same mapping.
- A missing, zero, negative or non-finite `resetAt` means no reset time
  (`nil`). The live API uses `resetAt: 0` after a window resets; never render
  it as a 1970 date.
- If `resetAt` is present and at or before the fetch time, treat the payload
  as already reset even when the API still reports the old `used`/`exceeded`
  values (observed server lag of several minutes): `used = 0`,
  `isLimited = false`, `resetAt = nil`, cap unchanged.
- `credits.monthlyCredits` -> monthly remaining credits in USD. It is the
  **remaining** amount, not the amount used.
- `credits.planId` -> fallback plan identifier when the subscription response
  has no `planId`.
- `credits.purchasedCredits` and `credits.freeCredits` -> extra credits in USD,
  shown separately when the extra-credits setting is on. They do not change the
  monthly plan gauge.
- `credits.belowThreshold` and `credits.creditThreshold` -> low-credit warning
  and threshold in USD.
- `moat` (top level, not inside `credits`) -> MOAT membership: `interval`,
  `currentPeriodEnd` (epoch ms), `cancelAtPeriodEnd`, `savingsTotalUsd`.
  Presence shows the MOAT badge and savings/renewal line. Ignore `discounts`.
- Ignore unrelated fields (the string `exceeded` reason, future additions).
- If no usable windows can be built, fail with `decode`.

### Optional: account metadata

`GET /v1/whoami?limits=1`

Live response: `{"success":true,"user":{"id":"...","name":"...",
"email":"...","userName":"mojoaar"},"org":null}`; `org` has an `id` when the
account belongs to an organization.

- Account name: trimmed `user.userName`, falling back to `user.email`.
- Organization id: trimmed `org.id`.
- `orgLimits` (optional array): organization spend limits with `scope`, `model`,
  `modelLabel`, `limit`, `spent`, `exceeded`, `resetAt` (ISO 8601) and
  `resetInterval` (`daily`, `weekly`, `monthly` or `total`). Mapped to spend
  limit rows; malformed entries are skipped.
- Any failure or malformed body is ignored (account name, org id and limits
  stay empty); it must not block the credits request.

### Optional: usage summary

`GET /v1/usage/summary` (add `orgId` when known; optional `since` as full ISO 8601 timestamp).

Live response is top-level (not wrapped in `summary`): `totalCost`, `totalCount`,
`completedCount`, `failedCount`, `totalTokens`, `totalTokensIn`,
`totalTokensOut`, `averageCost`, `successRate`, `periodBasis`, `periodStart`,
`daily` (currently an empty array), and credit totals.

- Without `since`, returns the current billing period.
- With `since`, returns totals from that timestamp; date-only values return
  HTTP 400.
- Fetched during provider refresh (to derive the exact monthly pool) and by the
  Usage window (for period/today totals). Failures fall back to the plan table
  or show an unavailable state and never block credits.
- `totalMonthlyCredits` is the monthly plan value spent this period; together
  with `credits.monthlyCredits` (remaining) it gives the live pool:
  `cap = totalMonthlyCredits + monthlyCredits`, `used = totalMonthlyCredits`.
- Do not rely on `daily`; it is empty in the live response.

### Optional: subscription metadata

`GET /v1/billing/subscriptions` (add `orgId` when known)

Live response shape:

```json
{
  "success": true,
  "data": {
    "planId": "individual-goat",
    "status": "active",
    "currentPeriodEnd": "2027-01-23T10:30:45.000Z"
  }
}
```

- `data.planId`: plan identifier. Normalize by trimming, lowercasing, removing
  one leading `individual-` or `personal-`, then keeping ASCII letters and
  digits only. So `individual-goat` -> `goat`; `teams-pro` -> `teamspro`.
- `data.monthlyCredits` (optional number): overrides the plan pool below when
  present. It is the monthly credit pool in USD.
- `data.currentPeriodEnd` (optional ISO 8601 with or without fractional
  seconds): monthly row reset time.
- Any failure is ignored: plan id, pool override and reset time stay empty.

### Plan pool table

Used **only** as the last-resort fallback monthly denominator when the
subscription gave no `monthlyCredits` and `/v1/usage/summary` is unavailable.
Caps and amounts shown for 5-hour and weekly windows always come from the
credits response.

| Normalized plan id | Display name | Monthly pool (USD) |
| --- | --- | --- |
| `go`, `gov1` | Go | 10 |
| `goat` | GOAT | 100 |
| `pro` | Pro | 110 |
| `prov1` | Pro | 80 |
| `provider` | Provider | 15 |
| `max`, `max10x` | Max 10x | 150 |
| `ultra`, `max20x` | Max 20x | 300 |
| `teamspro` | Team Pro | 40 |

Unknown plan ids are displayed as the raw `planId`. For the monthly window:

- Monthly pool precedence:
  1. Subscription `monthlyCredits` override when present.
  2. Summary-derived pool: `used = summary.totalMonthlyCredits`,
     `cap = totalMonthlyCredits + credits.monthlyCredits`.
  3. Plan pool table fallback when summary is unavailable.
- If a pool is known, value = money with `remaining = monthlyCredits`;
  `resetAt = currentPeriodEnd`; `isLimited = false`.
- If the plan is unknown and no pool exists, value = `remainingCredits
  monthlyCredits`; no bar and no `of $X`; `resetAt = currentPeriodEnd` if
  known.
- Live example on GOAT: summary `totalMonthlyCredits = 27.9370019657` and
  remaining `monthlyCredits = 42.0629980343` give cap `70`, used `27.94`,
  `39.9%` (`40%`), matching the web console even when the documented plan
  pool is `$100`.

Plan name on the card comes from the table display name if normalized, else
the raw `planId`, else absent. Window order is fixed: 5-hour, weekly, monthly.

## OpenCode Go

`GET https://opencode.ai/inference/go/v1/usage`

Headers: `Authorization: Bearer <apiKey>`; when an organization id is known,
also `x-opencode-org-id: <orgID>`.

Live response shape captured 2026-12-23 with a fresh API key (no
`x-opencode-org-id` header was needed for that account):

```json
{
  "usage": {
    "rolling": {
      "status": "ok",
      "percent": 0,
      "resetsAt": "2026-12-23T15:50:21.000Z"
    },
    "weekly": {
      "status": "ok",
      "percent": 99,
      "resetsAt": "2026-12-28T00:00:00.000Z"
    },
    "monthly": {
      "status": "ok",
      "percent": 0,
      "resetsAt": "2027-01-22T12:16:23.000Z"
    }
  }
}
```

Mapping:

- `usage.rolling` -> window `rolling`, `usage.weekly` -> `weekly`,
  `usage.monthly` -> `monthly` (in that order; omit absent entries).
- Each entry needs numeric `percent`; value is percent points.
- `status` is `ok` or `rate-limited`; `isLimited` is true only when `status`
  is `rate-limited`.
- `resetsAt` is an ISO 8601 timestamp (fractional seconds or plain).
  Nenpi also tolerates the older fixture shape: boolean `limited` and epoch
  millisecond `resetsAt`.
- A missing, zero, negative or non-finite numeric `resetsAt` means no reset
  time (`nil`); never render it as a 1970 date.
- If `resetsAt` is present and at or before the fetch time, treat the window
  as already reset: `percent = 0`, `isLimited = false`, `resetAt = nil`.
- If no windows are present, or a present entry lacks `percent`, fail with
  `decode`.
- Plan badge comes from the Settings OpenCode plan picker (`Auto`, `Go`,
  `Go Plus`, `Go Teams`), because the usage endpoint does not identify the
  plan.
- Workspace name comes from `GET https://opencode.ai/console/api/v2/me`
  (`workspace.name`) and is shown as the account name. Failure is ignored.
- If `/api/v2/me` reports the `budgets:read` scope, Nenpi also calls
  `GET https://opencode.ai/console/api/v2/budgets/members`, keeps the current
  credential's user or service account row, converts micro-cents to USD
  (100,000,000 micro-cents per USD), and shows it as a budget row. Failure is
  ignored.
- `x-opencode-org-id` is kept for compatibility when an organization id is
  configured, though current Go docs do not mention it.

Nenpi calls the remote endpoint directly and never depends on OpenCode or its
local service running. Older stored API keys return HTTP 401
`api_key_expired`; keys without an active Go subscription return HTTP 403
`EntitlementError` and map to `error.forbidden`.

### Optional: usage export

`GET https://opencode.ai/console/api/v2/usage/export?range=7d|30d|90d`
(optional `user_id` from `/api/v2/me`).

- Requires `usage:read` from `/console/api/v2/me`; members without export
  access get a permission state, not an error dialog.
- Returns CSV with one row per UTC day, provider, and model. Aggregated in
  Nenpi into daily cost and per-model cost/requests/tokens using exact USD
  decimal values. Results are cached in memory only for the open Usage window.
- Local daily Command Code history is stored at
  `~/Library/Application Support/Nenpi/history.json` for the Usage window;
  numbers only, 90-day retention, cleared when the provider key is removed.
  No credentials or OpenCode cookies are stored.

## DeepSeek API

`GET https://api.deepseek.com/user/balance`

Headers: `Authorization: Bearer <apiKey>`.

Live response shape:

```json
{
  "is_available": true,
  "balance_infos": [
    {
      "currency": "USD",
      "total_balance": "12.50",
      "granted_balance": "2.50",
      "topped_up_balance": "10.00"
    }
  ]
}
```

Mapping:

- `balance_infos[].currency` `USD` -> window `balanceUSD`, `CNY` -> window
  `balanceCNY`. Other currencies are ignored. Windows are ordered USD, then CNY.
- `total_balance` -> `.remainingCredits(Money)` with the API currency; balances
  are never converted. Missing, invalid or non-USD/CNY entries are skipped.
- `granted_balance` and `topped_up_balance` -> `ProviderDetails.balanceBreakdowns`
  in the same USD, then CNY order. A breakdown is kept only when both values are
  valid nonnegative decimals in the same currency; malformed or missing
  breakdown fields are ignored without failing the total balance. The card shows
  only nonzero pieces: `Topped up ... · Granted ...`.
- Balance-only rows (`.remainingCredits`) show no progress bar: a solid blue
  balance disc in Rings/Focus, and no empty track in Dense/Focus rows. Rings
  style leaves the redundant `... left` detail off.
- `is_available == false` -> `ProviderDetails.balanceUnavailable = true`, shown
  as a warning; it is not counted as a quota limit reached.
- If no usable balances exist, fail with `decode`; 401 maps to unauthorized,
  403 to forbidden.
- No history or usage endpoint exists. The Usage window has no DeepSeek charts.

Credentials: see DeepSeek API under Credentials above. The provider defaults
disabled for existing users.

Peak pricing schedule (`DeepSeekRateSchedule`): peak Monday to Friday
`01:00-04:00` and `06:00-10:00` UTC; all other times are off-peak. The card
shows the current tier with a countdown to the next scheduled transition. The
first transition after an exact boundary is the following one (for example at
`01:00` the next transition is `04:00`, and Friday `10:00` jumps to Monday
`01:00`). Chinese public holidays are off-peak, but Nenpi does not maintain a
holiday calendar; the card labels this as scheduled hours. Token price tables
are not hardcoded or used for calculations.

## Locales

All user-facing text comes from `shared/locales/*.json` (identical key sets and
placeholders, parity-tested). Locale codes are `en`, `da`, `de`, `es`, `fr`,
`it`, `sv`, and `nb` for Norwegian Bokmål; system preferences `nb-*` and `no-*`
map to `nb`. Placeholders are `{0}`, `{1}`. Dates and times inside strings are
already formatted by the rules above, not by locale date formatting. New
providers must add provider, window, error and state keys to every locale file.
