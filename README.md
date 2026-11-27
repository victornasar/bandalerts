# Band Alerts

The codebase is named `bandalerts`; the app is branded **Band Alerts**.

A personal macOS menu bar app that shows today's Stripe net volume across several Stripe accounts, plus approximate MRR, in the menu bar and in a floating panel.

## Build and run

Requirements: macOS 27, Xcode 27, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) only if you change `project.yml`.

```bash
cd ~/Documents/bandalerts
xcodegen generate                      # only after editing project.yml
xcodebuild -project bandalerts.xcodeproj -scheme bandalerts -configuration Release -derivedDataPath build build
open "build/Build/Products/Release/Band Alerts.app"
```

Optionally copy `Band Alerts.app` to `/Applications`. Run the money-logic tests with:

```bash
cd BandalertsCore && swift test
```

## Setup (about 2 minutes)

1. In Stripe, for each account: **Developers → API keys → Create restricted key**. Set **Balance**, **Charges** and **Subscriptions** to **Read**, and leave everything else at **None**.
2. Launch Band Alerts. The Settings window opens on first run.
3. Enter a name, paste the `rk_live_…` key, and click **Check & Add**. The key is checked against Stripe and then saved to your Keychain.
4. The menu bar shows today's total, and the panel shows each account.

## What the numbers mean

| Number | Definition |
|---|---|
| Today | The calendar day in America/Los_Angeles, midnight to midnight (DST handled) |
| Net (per account) | Sum of balance transaction `amount` (gross, settlement currency, **before fees**) created today, for reporting categories `charge`, `refund`, `refund_failure`, `dispute`, `dispute_reversal`, `payment_reversal`, `partial_capture_reversal`. Payouts, fees, transfers and so on are excluded |
| Total | Sum of USD lines only. An account that settles in another currency shows its own line, marked as not in the total |
| MRR (approx.) | Active subscriptions only. Each item's price × quantity converted to a month (yearly ÷ 12, weekly × 52/12, daily × 365/12, divided by interval count). Coupons and discounts are ignored. Metered and tiered items are left out (the tooltip shows how many) |

**Refresh.** The app polls every 30 seconds. Polling pauses while the Mac sleeps, the displays sleep, or the screen is locked, and runs a refresh on wake or unlock.

**Errors.** A failed refresh keeps the last good value and shows an orange clock badge (hover for the error). The app never shows 0 in place of an error:

- An account that has never loaded shows `—`.
- After midnight, yesterday's value is not shown as today's.
- If an account is missing, the total gets a ⚠︎ "incomplete" badge.

## Where things are stored

| What | Where |
|---|---|
| Stripe keys | Login Keychain only, service `local.bandalerts.stripe-restricted-key`, one item per account |
| Account names and order | UserDefaults (`local.bandalerts.app`, key `accounts.v1`). No keys |
| Panel position, size, mode, visibility | UserDefaults |

## Signing

The app is ad hoc signed ("Sign to Run Locally"), so no Apple account is needed. Because an ad hoc signature changes on every rebuild, macOS may ask "Band Alerts wants to use your confidential information stored in Keychain" the first time a new build reads a key. Click **Always Allow**.

To stop these prompts, sign in to Xcode with a free Apple ID ("Personal Team") and set `DEVELOPMENT_TEAM` and `CODE_SIGN_IDENTITY: "Apple Development"` in `project.yml`. A paid developer account is not needed for anything here.

## Layout

```
App/                 SwiftUI menu bar app, NSPanel, settings, Keychain, sleep/lock handling
BandalertsCore/      Swift package: LA day window, net volume, MRR, Stripe client, totals/staleness
  Tests/.../Fixtures Hand-written Stripe-shaped JSON (no live data)
project.yml          XcodeGen spec (bandalerts.xcodeproj is generated from it)
```
