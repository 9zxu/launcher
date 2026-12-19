#!/bin/sh
# Build a universal Launcher.app into .build/. Usage: scripts/bundle.sh [version]
# Signs with SIGN_ID if set, else ad-hoc.
set -e
cd "$(dirname "$0")/.."
VERSION=${1:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')}
VERSION=${VERSION:-0.0.0}

for ARCH in arm64 x86_64; do
  swift build -c release --product Launcher --triple "$ARCH-apple-macosx14.0"
done

APP=.build/Launcher.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
lipo -create -output "$APP/Contents/MacOS/Launcher" \
  .build/arm64-apple-macosx/release/Launcher .build/x86_64-apple-macosx/release/Launcher
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Launcher</string>
  <key>CFBundleIdentifier</key><string>local.launcher</string>
  <key>CFBundleName</key><string>Launcher</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Saving a clipboard image with ⌘S asks Finder which folder is open.</string>
</dict>
</plist>
PLIST
codesign -s "${SIGN_ID:--}" --force "$APP"
echo "$APP"
