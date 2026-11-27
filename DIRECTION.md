# Creative direction: Band Alerts
Status: agreed 2026-11-27

## 1. Context
- Product: a desktop app whose window is a desk of widgets (today's net volume across accounts, approximate MRR, each sale as it happens), plus a menu bar total and a slide-down sale card — [client, v1 2026-11-27]
- Audience: the founder running several Stripe products, looking at their own Mac — [client]
- The surfaces must: answer "how is today going?" in one glance, and make each sale feel like an event — [client: "every sale slides down from the top of the screen"]
- Values: stop opening the Stripe dashboard; feel like part of the desktop; distinct, not a basic widget — [client]

## 2. Positioning
- Category: revenue widgets for founders' Macs — [inferred]
- Alternatives: the Stripe dashboard and app; FounderDesk (named by the client as the feature reference); Apple-style system widgets — [client]
- Conventions:
  | Convention | Adopt / Challenge / Avoid | Why |
  | --- | --- | --- |
  | One big total as the first thing you see | Adopt | It is the question the founder asks |
  | Plain transparent / glassy cards that take on the wallpaper | Challenge | Makes every revenue widget interchangeable; the client wants it distinct |
  | Sale alert as a toast that slides down from the top | Adopt | The client asked for it by name |
  | Stripe purple, green "+%" ticker colours | Avoid | Borrowed identity; reads as a trading app |
- Intended perception: P1 "I know today's number" → check: the total is the largest thing on the Today widget and survives a blur; P2 "money just came in" → check: every sale shows orange somewhere, and nothing else does; P3 "this is Band Alerts" → check: the band stack or the logomark is visible on every surface
- Sophistication: considered — a personal tool used daily, built with care, not a luxury object
- Differentiate on: the name made literal. A band is a stack of cash; each sale adds one.

## 3. Directions explored
| Axis | Bands (selected) | Receipt | Scoreboard |
| --- | --- | --- | --- |
| Composition | big total left, band stack right | till-roll list | split-flap total on a slab |
| Scale | one huge number per widget | even, mono | huge digits |
| Imagery | data as a picture: one band per sale | paper slip, stamp | departure board |
| Signature device | the growing band stack | PAID stamp | flipping digits |
| Colour proportion | near-black ground, orange only for sales | cream ground, orange stamp | orange field |
| Surface | solid, rounded 26pt, real shadow | paper, torn edge | slab, mechanical motion |
| House-style markers | 1 (H5 partly) | 4 | 1 |

## 4. Selected direction
Bands — [approved: client asked for the recommendation]
Dark, solid widgets that look like objects on the desktop. Today's total is the big moment; beside it a stack of orange bands grows by one per sale. A sale arrives as an orange band that slides down from the top of the screen.
The one memorable thing: the stack of bands growing through the day.

## 5. Design system
- Type: SF Pro Rounded bold for amounts (tabular figures), SF Pro for words. Total 40pt, sale amount 24pt (card) / 15pt (list), labels 11–13pt.
- Colour: card #141416, edge white 8%; text white; secondary white 56%; tertiary white 42% (timestamps only); orange #FF4D00 for sales only; fresh orange #FF8A52 for the newest band for 60 s and for warnings in words; renewals grey #5C5C5C.
- Surface: corner radius 26 (widgets), 20 (sale card), continuous; soft black shadow; sale card adds an orange glow.
- Motion: sale card slides in 0.45 s with a slight overshoot, holds 5 s, slides out 0.3 s. A new band drops onto the stack with a spring. A dragged widget lifts (1.03×, deeper shadow). Reduce Motion: fades only.
- Tokens live in `App/DesignSystem.swift` (`DS`); values, contrast and rules in `DESIGN-SYSTEM.md`, which supersedes the colour line above.

## 6. Constraints
- C1 Bright brand orange (#FF4D00) appears only as marks: the logomark, sale bands and new-sale ticks. Orange that carries text or is clickable uses the deep action orange (#D63B00). Status is amber or rose, never orange → check: an idle Today widget shows orange only in the logo and bands
- C2 The total is the largest text on the Today widget and never overlaps the band stack → check: render with 14 sales.
- C3 Every warning is in words, not only an icon → check: stale and incomplete states.
- C4 The sale card shows amount, who, where and what in one line each, readable in 5 seconds → check: banner render.
- C5 Widgets look the same on light and dark wallpapers (opaque body) → check: both wallpapers.

## 7. Avoid
- Redrawing the brand in code: the logomark always comes from `Logomark` / `MenuBarIcon` in the asset catalog [approved 2026-11-27]
- Glassy or translucent widget bodies
- Green/red ticker colours and "+%" badges
- Stripe purple
- Emoji or confetti on the sale card
- Bright #FF4D00 behind text (white on it is 3.3:1)

## 8. Decisions and open questions
- Decided (v1): Band Alerts is a desktop app. Its window looks like a Mac desktop (dark desk with a faint dot grid, or the user's wallpaper) and holds the widgets; drag anywhere, 10pt snap. Apple widgets and free-floating desktop windows were both tried and dropped the same day — [client, 2026-11-27]
- Decided: Settings is a standard toolbar-tab settings window (Accounts, Sales, Desk) — [client]
- Decided: the real logomark heads every widget, the desk's title bar, the Connect screen and the sale card; the drawn band stack stays only as the per-sale data graphic — [client, 2026-11-27]
- Decided: sale card shows amount, account, first name, city, plan; every payment counts, renewals marked — [client]
- Decided: soft sound, mutable from the menu — [client]
- Open: widget sizes and more widget kinds (goal, MRR trend) — after living with v1 for a week
