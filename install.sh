#!/bin/bash
# Puts the last build into Applications. Run it after build.sh, with Recap closed.
set -euo pipefail
cd "$(dirname "$0")"
zip=${1:-build/Recap-app.zip}
apps=${RECAP_APPS:-/Applications}
target="$apps/Recap.app"
fail() { echo "Not installed: $*" >&2; exit 1; }
busy() { pgrep -x Recap >/dev/null || pgrep -x recap-core >/dev/null; }

[[ -f "$zip" ]] || fail "run ./build.sh first."
# Same volume as the target, so that the final step is a rename.
stage=$(mktemp -d "$apps/.recap-install.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto -x -k "$zip" "$stage"
app="$stage/Recap.app"
codesign --verify --deep --strict -R='identifier "local.recap.macos"' "$app" || fail "the signature is broken."
# macOS would treat a throwaway build as a new app and ask for permissions again.
info=$(codesign -dvv "$app" 2>&1)
if [[ "$info" == *Signature=adhoc* ]]; then
  fail "this is a RECAP_ADHOC build. Run ./build.sh without it."
fi
if busy; then fail "Recap is running. Quit it from its menu, then run ./install.sh again."; fi
if [[ -e "$target" ]]; then
  id=$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist") || id=
  [[ "$id" == local.recap.macos ]] || fail "$target is another app."
  mv "$target" "$stage/previous.app"
fi
if ! mv "$app" "$target"; then
  if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$target"; fi
  fail "could not write to $apps."
fi
echo "Installed $target $(plutil -extract CFBundleShortVersionString raw "$target/Contents/Info.plist")"
