#!/bin/bash
# Builds WorldSim.app (a self-contained macOS application bundle) in dist/.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="dist/WorldSim.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp ".build/release/WorldSim" "$APP/Contents/MacOS/WorldSim"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature so Finder / Gatekeeper launch it cleanly on this Mac.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "Built $APP"
echo "Launch with: open $APP"
