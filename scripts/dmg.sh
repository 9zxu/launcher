#!/bin/sh
# Package an ad-hoc signed Launcher.app into dist/Launcher-<version>.dmg. Usage: scripts/dmg.sh <version>
set -e
cd "$(dirname "$0")/.."
VERSION=${1:?usage: scripts/dmg.sh <version>}
SIGN_ID= scripts/bundle.sh "$VERSION"

STAGE=.build/dmg
rm -rf "$STAGE"
mkdir -p "$STAGE" dist
cp -R .build/Launcher.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "dist/Launcher-$VERSION.dmg"
hdiutil create -quiet -volname Launcher -srcfolder "$STAGE" -format UDZO "dist/Launcher-$VERSION.dmg"
shasum -a 256 "dist/Launcher-$VERSION.dmg"
