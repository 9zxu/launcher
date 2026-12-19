#!/bin/sh
# Release a version: build the dmg, tag, publish the GitHub release, and bump the Homebrew cask.
# Usage: scripts/release.sh <version> [notes.md]   (without notes, GitHub generates them)
# TAP points at the homebrew-tap checkout; defaults to ../homebrew-tap.
set -e
cd "$(dirname "$0")/.."
VERSION=${1:?usage: scripts/release.sh <version> [notes.md]}
NOTES=$2
TAP=${TAP:-../homebrew-tap}
CASK="$TAP/Casks/launcher.rb"

[ -z "$(git status --porcelain)" ] || { echo "launcher has uncommitted changes" >&2; exit 1; }
[ -z "$(git -C "$TAP" status --porcelain)" ] || { echo "$TAP has uncommitted changes" >&2; exit 1; }
[ -f "$CASK" ] || { echo "missing $CASK" >&2; exit 1; }
! git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null || { echo "tag v$VERSION exists" >&2; exit 1; }
[ -z "$NOTES" ] || [ -f "$NOTES" ] || { echo "missing $NOTES" >&2; exit 1; }

git push -q
scripts/dmg.sh "$VERSION"
DMG="dist/Launcher-$VERSION.dmg"
SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)

git tag "v$VERSION"
git push -q origin "v$VERSION"
if [ -n "$NOTES" ]; then
  gh release create "v$VERSION" "$DMG" --title "v$VERSION" --notes-file "$NOTES"
else
  gh release create "v$VERSION" "$DMG" --title "v$VERSION" --generate-notes
fi

git -C "$TAP" pull -q --ff-only
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
git -C "$TAP" commit -q -m "feat(launcher): update to v$VERSION" -- Casks/launcher.rb
git -C "$TAP" push -q
echo "Released v$VERSION. Update with: brew upgrade launcher"
