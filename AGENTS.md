# bandalerts

Codebase name: `bandalerts` (project, target, scheme, bundle ID, Keychain service, defaults keys). Brand / user-facing name: **Band Alerts** (two words, title case, like "Cash App"). Use the brand in anything the user sees.

Personal macOS desktop app showing today's Stripe net volume (America/Los_Angeles day) across several Stripe accounts, approximate MRR and each sale: a desk window of draggable widgets, a slide-down sale card, and a menu bar total. Visual rules: DIRECTION.md.

- Money logic lives in `BandalertsCore/` (Swift package). Test with `cd BandalertsCore && swift test`.
- App target lives in `App/`. Build without Xcode: `./scripts/build-app.sh` (SwiftPM + ad-hoc signed `.app`). Do not use `xcodebuild` / XcodeGen for day-to-day builds.
- Brand images: `App/Resources/*.svg` and `AppIcon.icns` via `BrandImages` / `Bundle.main`. Keep `Assets.xcassets` as source reference only (no `actool`).
- Stripe keys live only in the macOS Keychain. Never put keys in source, config, logs, UserDefaults, fixtures, or git.

## Hechent

- Before the first edit for any request to change code, config, or docs, use the `assess` skill.
- When decisions must be settled with the user before building, or a decision already agreed is unsettled during implementation, use the `grill` skill.
- When asked to verify or self-review a change, and before saying a change works or opening a PR, use the `verify` skill. An obvious, narrowly scoped Light change may be checked directly, as `assess` describes.
