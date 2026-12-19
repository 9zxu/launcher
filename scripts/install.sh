#!/bin/sh
# Build Launcher.app, install it to ~/Applications, and launch it.
# Window commands and paste-after-choosing need Accessibility. macOS ties that grant to the code
# signature: with an ad-hoc signature every reinstall may drop it. A stable identity keeps it: SIGN_ID if
# set, else the self-signed "me-dev" identity when the keychain has it, else ad-hoc.
set -e
cd "$(dirname "$0")/.."
if [ -z "$SIGN_ID" ] && security find-identity -p codesigning | grep -q '"me-dev"'; then
  export SIGN_ID=me-dev
fi
scripts/bundle.sh "$@"

APP="$HOME/Applications/Launcher.app"
pkill -x Launcher 2>/dev/null || true
rm -rf "$APP"
cp -R .build/Launcher.app "$APP"
open "$APP"
echo "Installed $APP"
echo "⌘Space: search. ⌘⇧V: clipboard. Grant Accessibility to Launcher for window commands and paste."
