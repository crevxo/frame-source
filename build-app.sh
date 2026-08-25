#!/bin/bash
# Build "Frame.app" — a real macOS bundle you can double-click or drag to /Applications.
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="${CONFIG:-release}"

echo "▸ Building ($CONFIG)…"
swift build -c "$CONFIG"

BIN="$(swift build -c "$CONFIG" --show-bin-path)/Frame"
APP="build/Frame.app"

echo "▸ Bundling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Frame"
cp Info.plist "$APP/Contents/Info.plist"
# Copy icon if it exists
if [ -f AppIcon.icns ]; then
  cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

# Ad-hoc sign so Gatekeeper lets it launch locally.
codesign --force --deep --sign - "$APP" >/dev/null

echo "✓ Built: $APP"
echo "  Open with:  open \"$APP\""
echo "  Install:    cp -R \"$APP\" /Applications/"
