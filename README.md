# Band Alerts

The codebase is named `bandalerts`; the app is branded **Band Alerts**.

A personal macOS desktop app that shows today's Stripe net volume across several Stripe accounts, plus approximate MRR and every sale. Its window is a desk: widgets (Today, Latest Sales, Accounts) that you drag anywhere. Each new sale slides down from the top of the screen, even when the window is in the background, and the menu bar shows today's total.

## Build and run

Requirements: macOS 26+, [Xcode Command Line Tools](https://developer.apple.com/download/all/) (not the Xcode app). No Apple Developer account.

```bash
cd ~/Documents/bandalerts
./scripts/build-app.sh                 # release → dist/ + /Applications/Band Alerts.app
open "/Applications/Band Alerts.app"
```

`./scripts/build-app.sh debug` for a debug build. Set `BANDALERTS_SKIP_INSTALL=1` to only write `dist/Band Alerts.app`.

The script pins `SDKROOT` to the macOS 26 SDK when present: the 27 SDK's SwiftUI needs an Xcode-only macro plugin (`SwiftUIMacros`), while SDK 26 still builds with Command Line Tools alone.

Money-logic tests:

```bash
cd BandalertsCore && swift test
```

(`swift test` on CLT 27 may need `-Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing` and the same SDK 26 pin.)

Legacy `project.yml` / `bandalerts.xcodeproj` are unused; keep them only as historical reference.

## Setup (about 2 minutes)

1. In Stripe, for each account: **Developers → API keys → Create restricted key**. Choose **Custom permissions** and set **Balance**, **Subscriptions**, **Charges**, **Customers**, **Invoices** and **Products** to **Read**. Leave everything else at **None**. The last four are only for sale cards; without them the totals still work and the Sales widget says what's missing.
2. Launch Band Alerts. The desk opens with an **Add Stripe Key…** button.
3. Enter a name, paste the `rk_live_…` key, and click **Check & Add**. The key is checked against Stripe and then saved to your Keychain.
4. The menu bar shows today's total. The desk fills in: drag a widget to move it (it snaps to a 10-point grid and stays inside the window), right-click to remove it, and add it back from the desk's own menu bar (**Widgets**). The desk has a Mac-style menu bar: **Band Alerts** (Settings, Quit), **Widgets** (add, remove, reset layout), **Sales** (refresh, sample sale, sound), **View** (background), with today's sales, total, Settings and a clock on the right. Settings (⌘,, the gear, or **Band Alerts → Settings…**) opens as a dialog over the desk (the desk blurs behind it; Esc, ✕ or a click outside closes it), with a searchable sidebar of three sections: **Accounts** (keys), **Sales** (sound, sample sale card) and **Desk** (background: Band Alerts dark or your Mac's wallpaper; reset layout). Closing the window keeps Band Alerts running; click its Dock icon or the menu bar icon to bring the desk back.

## What the numbers mean

| Number | Definition |
|---|---|
| Today | The calendar day in America/Los_Angeles, midnight to midnight (DST handled) |
| Net (per account) | Sum of balance transaction `amount` (gross, settlement currency, **before fees**) created today, for reporting categories `charge`, `refund`, `refund_failure`, `dispute`, `dispute_reversal`, `payment_reversal`, `partial_capture_reversal`. Payouts, fees, transfers and so on are excluded |
| Total | Sum of USD lines only. An account that settles in another currency shows its own line, marked as not in the total |
| MRR (approx.) | Active subscriptions only. Each item's price × quantity converted to a month (yearly ÷ 12, weekly × 52/12, daily × 365/12, divided by interval count). Coupons and discounts are ignored. Metered and tiered items are left out (the tooltip shows how many) |

**Refresh.** The app polls every 30 seconds. Polling pauses while the Mac sleeps, the displays sleep, or the screen is locked, and runs a refresh on wake or unlock.

**Goals.** The Goals widget shows progress to your next MRR milestone ($1k, $5k, $10k, $25k…, or a custom goal) and, if you set one, today's revenue goal. Crossing either slides in a card once; goals already passed when the app opened aren't celebrated. Goals count every account, whatever the switcher shows.

**Evening summary.** Once a day at the time you choose (default 8 PM), a card slides in with today's revenue and sales; click it for the full summary (best account, top country, distance to your goals). **Sales → Show Today's Summary** opens it any time.

**Account switcher and sizes.** The desk menu bar's **Accounts** menu shows all accounts combined or one at a time; the widgets, menu bar total and summary follow it, while sale cards still arrive for every account. Right-click a widget → **Size** for Compact, Regular or Large (Large lists show more rows).

**Sales.** Each refresh also reads today's charges (one page of 100, newest first). A charge Band Alerts hasn't seen before slides down as a card for five seconds, with a soft sound unless **Sale Sound** is off. Sales from before the app started never get a card. A renewal is marked "Renewal"; first payments and one-off purchases aren't. More than three at once collapse into one card.

**Errors.** A failed refresh keeps the last good value and says so in words (the menu adds "cached"; the Today widget says "Couldn't refresh"). The app never shows 0 in place of an error:

- An account that has never loaded shows `—`.
- After midnight, yesterday's value is not shown as today's.
- If an account is missing, the total gets a ⚠︎ "incomplete" badge.

## Where things are stored

| What | Where |
|---|---|
| Stripe keys | Login Keychain only, service `local.bandalerts.stripe-restricted-key`, one item per account |
| Account names and order | UserDefaults (`local.bandalerts.app`, key `accounts.v1`). No keys |
| Sale sound, desk background, widget layout | UserDefaults |
| Sales (names, cities) | Memory only; never written to disk |

## Signing

Release builds run with the hardened runtime (blocks code injection) and without `get-task-allow` (no debugger can attach). Install only Release builds in `/Applications`; Debug builds are for development.

The app is ad hoc signed ("Sign to Run Locally"), so no Apple account is needed. Because an ad hoc signature changes on every rebuild, macOS may ask "Band Alerts wants to use your confidential information stored in Keychain" the first time a new build reads a key. Click **Always Allow**.

A paid Apple Developer account is not needed for anything here.

## Layout

```
App/                 SwiftUI desk, widgets, sale card, menu bar, settings, Keychain, sleep/lock
App/Resources/       Brand SVGs + AppIcon.icns (loaded via Bundle.main; no actool)
BandalertsCore/      Swift package: LA day window, net volume, MRR, Stripe client, totals/staleness
  Tests/.../Fixtures Hand-written Stripe-shaped JSON (no live data)
Package.swift        SwiftPM app package (depends on BandalertsCore)
scripts/build-app.sh Assemble, ad-hoc sign, install Band Alerts.app
```
