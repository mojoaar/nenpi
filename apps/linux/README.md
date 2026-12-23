# Nenpi for Linux

Placeholder for the future tray app (Rust/GTK or Go, TBD). Nothing is
implemented here yet.

It should be a small sibling of `apps/macos`, not a fork:

- Read the same provider contract in [`docs/providers.md`](../../docs/providers.md)
  (plain HTTPS endpoints, JSON fields, credential sources, refresh policy,
  error categories and display rules).
- Load the same UI strings from `shared/locales/en.json` and
  `shared/locales/da.json`.
- Use the menu-bar/tray icon from `shared/branding/nenpi-menubar.svg` and the
  brand rules in [`docs/brand.md`](../../docs/brand.md).
- Keep ISO dates, 24-hour times and money as amount + ISO 4217 currency code.
- Keep secrets out of plain config files; use the platform secret store.
