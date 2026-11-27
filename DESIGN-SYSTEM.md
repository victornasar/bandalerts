# Band Alerts design system

The rules every Band Alerts surface follows. Code: `App/DesignSystem.swift` (`DS`). Views use the semantic
tokens below, never raw colours, sizes or spacing. The direction behind it is in `DIRECTION.md`.

A specimen of every token renders in debug builds: `"Band Alerts.app/Contents/MacOS/Band Alerts" --render-widgets <dir>` → `specimen.png`.

## Colour

Built from the brand orange (logomark and app icon) in OKLCH. The neutrals are "ink": greys tinted
toward the brand hue (37°, chroma ≤ 0.008), so they read as part of the orange rather than as cool
system grey. Band Alerts is dark-only, and Settings is shown dark too.

| Role (`DS.Palette`) | HEX | OKLCH | Use |
| --- | --- | --- | --- |
| `ground` | #0C0A09 | 0.145 0.004 37 | The desk behind everything |
| `surface` | #171413 | 0.195 0.005 37 | Widget cards, Connect card |
| `raised` | #231F1E | 0.245 0.006 37 | Desk controls, hover |
| `border` | #363230 | 0.32 0.007 37 | Hairline edges, dividers, empty bands |
| `text` | #F7F4F4 | 0.97 0.003 37 | Figures, names, titles |
| `textMuted` | #9D9795 | 0.68 0.008 37 | Labels, row subtitles, MRR |
| `textFaint` | #76706E | 0.55 0.008 37 | Timestamps only, never body copy |
| `brand` | #FF4D00 | 0.668 0.224 37 | Logomark, sale bands, new-sale ticks. Graphics only |
| `brandLight` | #FF8A52 | 0.76 0.146 37 | The newest band, briefly |
| `action` | #D63B00 | 0.581 0.199 36 | Buttons, toggles, focus (the app's accent colour), the sale card |
| `onAction` | #FFFFFF | — | Text on `action` |
| `renewal` | #76706E | — | Renewal ticks (a sale, but not a new one) |
| `warning` | #F7B83D | 0.82 0.15 80 | Couldn't refresh, missing permissions, test-mode badge |
| `danger` | #F55A7D | 0.68 0.19 10 | Errors (bad key) |

### Contrast (WCAG 2.2, calculated)

| Pair | Ratio | Passes for |
| --- | --- | --- |
| text on surface | 16.76:1 | body |
| textMuted on surface | 6.37:1 | body |
| textFaint on surface | 3.76:1 | large text and graphics only, so timestamps only |
| brand on surface | 5.51:1 | graphics, body |
| warning on surface | 10.37:1 | body |
| danger on surface | 5.80:1 | body |
| renewal tick on surface | 3.76:1 | meaningful graphic (3:1) |
| white on action | 4.68:1 | body |
| white on brand | **3.33:1** | **large text only**: never put normal text on #FF4D00 |

### Rules

1. `brand` (#FF4D00) is for marks: the logomark, bands and ticks. Anything orange that carries text uses `action` (#D63B00).
2. Money coming in is the only thing drawn in `brand` besides the logo. Status uses `warning` and `danger`, never orange, and always with words.
3. The logomark comes from the asset catalog (`Logomark`, `MenuBarIcon`). It's never redrawn in code.
4. No gradients on surfaces. The desk is the one exception: a quiet `surface`→`ground` fall-off with a `border` dot grid.

## Type (`DS.Typography`)

SF Pro for words, SF Pro Rounded for money (always `monospacedDigit()`).

| Role | Spec | Use |
| --- | --- | --- |
| `display` | 32 bold rounded | Today's total |
| `amountHero` | 24 bold rounded | Amount on the sale card |
| `heading` | 17 semibold | Connect card |
| `amount` / `amountStrong` | 15 semibold / bold rounded | Amounts in lists / a list's total |
| `menu` / `menuBold` | 13 medium / bold | The desk's menu bar (app name in bold, like the Mac) |
| `title` | 13 semibold | Names, row titles, dialogs |
| `body` / `bodyMedium` | 12 regular / medium | Messages |
| `metric` | 12 medium rounded | MRR |
| `small` | 11 | Row subtitles |
| `label` | 11 semibold | Widget headers, field labels |
| `caption` | 10 | Timestamps, status |

## Space (`DS.Space`), named by relationship

`tight` 4 (icon to label) · `related` 8 (lines that belong together) · `item` 10 (list items) · `inset` 16 (card padding) · `group` 24 (between groups) · `desk` 40 (desk margin).

## Shape and depth

- Radius (`DS.Radius`): `card` 24 · `banner` 20 · `tile` 10 · `mark` 2. Continuous corners. Edges are a `border` hairline (0.5pt).
- Elevation (`DS.Elevation`): `card` (resting widget), `lifted` (being dragged, plus 1.03× scale), `banner` (sale card over other apps, plus a brand-orange glow).

## Motion (`DS.Motion`)

`quick` 0.25 s spring (lift) · `standard` 0.35 s spring (add/remove) · `band` 0.55 s spring with bounce (a band lands) · sale card 0.45 s in, 5 s hold, 0.3 s out. Reduce Motion: fades only.

## Components

| Component | Built from |
| --- | --- |
| `DeskCard` | surface, border hairline, radius card, elevation card, inset padding |
| `WidgetHeader` | Logomark 12pt + label in textMuted, optional trailing caption |
| `SaleRowView` | brand or renewal tick, title + small, amount |
| `BandStackView` | brand bands (6pt, radius mark), border outlines when empty |
| `SaleBannerView` | action surface, white logomark tile, title + body, amountHero |
| Buttons and toggles | System controls with the accent colour (`AccentColor` asset = action) |

## Sanctioned exceptions

- The menu bar label is drawn in the system template style (black, tinted by macOS), not DS colours.
- Settings forms use system grouped-form layout, in dark appearance with the brand accent.
