#!/usr/bin/env bash
# Build Band Alerts with SwiftPM (no Xcode) and install to /Applications.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-release}"
case "$CONFIG" in
  release|Release) SWIFT_CONFIG=release; LABEL=Release ;;
  debug|Debug)     SWIFT_CONFIG=debug;   LABEL=Debug ;;
  *) echo "usage: $0 [release|debug]"; exit 2 ;;
esac

APP_NAME="Band Alerts"
BUNDLE_ID="local.bandalerts.app"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
BIN_NAME="BandAlerts"

# CLT quirk: macOS 27 SDK SwiftUI needs SwiftUIMacros (Xcode-only). SDK 26 keeps @State
# as a property wrapper, so builds work with Command Line Tools alone.
CLT_SDKS="/Library/Developer/CommandLineTools/SDKs"
if [[ -z "${SDKROOT:-}" ]]; then
  if [[ -d "$CLT_SDKS/MacOSX26.sdk" ]]; then
    export SDKROOT="$CLT_SDKS/MacOSX26.sdk"
  elif [[ -d "$CLT_SDKS/MacOSX26.5.sdk" ]]; then
    export SDKROOT="$CLT_SDKS/MacOSX26.5.sdk"
  else
    FALLBACK="$(ls -d "$CLT_SDKS"/MacOSX26*.sdk 2>/dev/null | sort -V | tail -1 || true)"
    if [[ -n "$FALLBACK" ]]; then
      export SDKROOT="$FALLBACK"
    fi
  fi
fi
if [[ -n "${SDKROOT:-}" ]]; then
  echo "==> SDKROOT=$SDKROOT"
fi

echo "==> swift build ($SWIFT_CONFIG)"
swift build -c "$SWIFT_CONFIG" --product BandAlerts

BIN="$(swift build -c "$SWIFT_CONFIG" --product BandAlerts --show-bin-path)/$BIN_NAME"
if [[ ! -x "$BIN" ]]; then
  echo "error: missing binary at $BIN" >&2
  exit 1
fi

echo "==> assemble $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$ROOT/App/Info.plist" "$APP/Contents/Info.plist"
echo -n 'APPL????' > "$APP/Contents/PkgInfo"
cp "$BIN" "$APP/Contents/MacOS/$BIN_NAME"
chmod +x "$APP/Contents/MacOS/$BIN_NAME"

# Brand assets into Contents/Resources (loaded via Bundle.main — not SwiftPM's Bundle.module).
cp "$ROOT/App/Resources/"*.svg "$APP/Contents/Resources/" 2>/dev/null || true
if [[ -f "$ROOT/App/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/App/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
echo "    resources: $(ls "$APP/Contents/Resources" | tr '\n' ' ')"

echo "==> codesign (ad hoc, hardened runtime)"
codesign --force --sign - --identifier "$BUNDLE_ID" \
  --options runtime \
  --entitlements "$ROOT/App/BandAlerts.entitlements" \
  "$APP"

codesign --verify --deep --strict "$APP"
echo "    signed OK"

if [[ "${BANDALERTS_SKIP_INSTALL:-}" == "1" ]]; then
  echo "==> skip install (BANDALERTS_SKIP_INSTALL=1); app at $APP"
  exit 0
fi

echo "==> install /Applications/$APP_NAME.app"
# Quit a running copy so we can replace it.
if pgrep -xq "$BIN_NAME" || pgrep -f "/Applications/$APP_NAME.app/Contents/MacOS" >/dev/null 2>&1; then
  osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
  sleep 1
fi
rm -rf "/Applications/$APP_NAME.app"
ditto "$APP" "/Applications/$APP_NAME.app"
echo "==> done ($LABEL). open \"/Applications/$APP_NAME.app\""
