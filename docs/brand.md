# Nenpi Brand Guidelines

## Name

Nenpi (燃費) — "fuel efficiency / burn rate."

- 燃 = burn; 費 = cost/expense.
- Pronounced "nen-pee".
- Short, punchy, Japanese-dev-native voice.

Do not translate or transliterate the name. The descriptor above should appear at
the top of the future web page, on the README, and in marketing material.

## Voice and tone

- Short, punchy, and developer-native. Say what the numbers are and move on.
- English and Danish share the same concise voice and ISO dates with a 24-hour
  clock.

## Mark

The marketing mark is a deep petrol-blue squircle with a golden-orange flame
cut-out, so the petrol background shows through the flame's inner shape.

| Element | Value |
| --- | --- |
| Background | Radial gradient `#1d5f73` at 30% 12% → `#0f3645` at 55% → `#081e28` |
| Flame | Gradient `#ffe9a8` → `#ffb02e` at 50% → `#ff6a00` |
| App icon canvas | 1024×1024, rounded square inset ~824×824, corner radius 185, transparent outside |
| Flame size | Flame viewport ~66% of the squircle |

### Variants

- **Marketing mark:** `shared/branding/nenpi-mark.svg` plus generated PNGs and
  favicon. Always on the petrol-blue squircle.
- **Menu-bar icon:** solid monochrome flame silhouette only, no cut-out
  (`shared/branding/nenpi-menubar.svg`, exported as an 18×18 pt vector PDF).
  Use as a macOS template image so it adapts to light and dark menu bars.
- **Wordmark and lockup:** `wordmark.svg` and `nenpi-lockup.svg`.

### Colours

- Petrol light: `#1d5f73`
- Petrol mid: `#0f3645`
- Petrol dark: `#081e28`
- Flame highlight: `#ffe9a8`
- Flame mid: `#ffb02e`
- Flame tip: `#ff6a00`

### Clear space and minimum sizes

- Keep clear space of at least 25% of the mark width on all sides.
- Minimum sizes: app icon 16 px, favicon 32 px, menu-bar icon 18 pt.

### Light and dark use

- The marketing mark always sits on its petrol-blue squircle; do not strip the
  squircle for the marketing mark.
- The menu-bar icon is always monochrome template artwork; the system colours it
  for the menu bar.

### Don'ts

- Don't recolour the flame or the squircle.
- Don't put the menu-bar icon on a coloured squircle.
- Don't translate or transliterate the name.
- Don't stretch, skew, or add effects to the mark or wordmark.

## Exporting assets

Run `scripts/export-branding.sh` locally after changing an SVG master. It needs
`rsvg-convert`, `iconutil`, and `python3` (standard library only, to pack the
favicon). Generated outputs are committed so CI never runs the exporter.
