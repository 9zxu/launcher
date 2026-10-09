#!/bin/sh
# Build Launcher.app and install it to ~/Applications, then launch it.
# Window commands and paste-after-choosing need Accessibility. macOS ties that grant to the code
# signature: with an ad-hoc signature every reinstall may drop it. A stable identity keeps it: SIGN_ID if
# set, else the self-signed "me-dev" identity when the keychain has it, else ad-hoc.
set -e
cd "$(dirname "$0")/.."

swift build -c release --product Launcher
BIN=$(swift build -c release --show-bin-path)

APP="$HOME/Applications/Launcher.app"
pkill -x Launcher 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN/Launcher" "$APP/Contents/MacOS/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Launcher</string>
  <key>CFBundleIdentifier</key><string>local.launcher</string>
  <key>CFBundleName</key><string>Launcher</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Saving a clipboard image with ⌘S asks Finder which folder is open.</string>
</dict>
</plist>
PLIST
if [ -z "$SIGN_ID" ] && security find-identity -p codesigning | grep -q '"me-dev"'; then
  SIGN_ID=me-dev
fi
codesign -s "${SIGN_ID:--}" --force "$APP"
open "$APP"
echo "Installed $APP"
echo "⌘Space: search. ⌘⇧V: clipboard. Grant Accessibility to Launcher for window commands and paste."
