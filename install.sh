#!/bin/bash
# Puts the last build into Applications. Run it after build.sh, with Recap closed.
# RECAP_APPS sets another existing folder, such as ~/Applications. Never needs sudo.
# Exit code 3 means Recap is running and nothing was changed.
set -euo pipefail
cd "$(dirname "$0")"
zip=${1:-build/Recap-app.zip}
apps=${RECAP_APPS:-/Applications}
target="$apps/Recap.app"
fail() { echo "Not installed: $1" >&2; exit "${2:-1}"; }
# pgrep: 0 found, 1 not found, anything else is an error. An error never counts as idle.
running() {
  local code=0
  /usr/bin/pgrep -x "$1" >/dev/null || code=$?
  case $code in
  0) return 0 ;;
  1) return 1 ;;
  *) fail "could not check whether $1 is running (pgrep $code)." ;;
  esac
}
busy() { running Recap || running recap-core; }

[[ -f "$zip" ]] || fail "run ./build.sh first."
[[ -d "$apps" ]] || fail "the folder $apps does not exist. Create it first: mkdir -p \"$apps\""
if [[ ! -w "$apps" || ! -x "$apps" ]]; then
  fail "you have no permission to write to $apps. Do not use sudo. Install for your user only:
  mkdir -p ~/Applications
  RECAP_APPS=~/Applications ./install.sh"
fi
# Only builds signed by this Mac's own Recap certificate.
signer=$(./signing.sh id) || fail "no local signing identity. Run ./signing.sh setup."
[[ "$signer" =~ ^[0-9A-F]{40}$ ]] || fail "unexpected signing identity."
# Same volume as the target, so that the final step is a rename.
stage=$(mktemp -d "$apps/.recap-install.XXXXXXXX") || fail "could not write to $apps."
installed=0
moved=0 # 1 once this script starts moving the installed app to $previous
previous=
finish() {
  if [[ $installed == 0 && $moved == 1 && -d "$previous" ]]; then
    # Interrupted after the old app was moved aside: put it back, or keep it.
    if [[ -e "$target" || -L "$target" ]] || ! mv "$previous" "$target"; then
      echo "The previous Recap is kept in $previous" >&2
      return
    fi
  fi
  rm -rf "$stage"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
# The archive gets its own folder. Nothing from it is ever used as the previous app.
unpacked="$stage/unpacked"
mkdir "$unpacked"
ditto -x -k "$zip" "$unpacked"
app="$unpacked/Recap.app"
# Every folder down to the worker must be real too, or the worker could be outside the app.
for dir in "$app" "$app/Contents" "$app/Contents/MacOS"; do
  [[ -d "$dir" && ! -L "$dir" ]] || fail "${dir#"$unpacked/"} in the archive is not a real folder."
done
worker="$app/Contents/MacOS/recap-core"
[[ -f "$worker" && ! -L "$worker" ]] || fail "recap-core in the archive is not a real file."
for part in "Recap.app:local.recap.macos" "Recap.app/Contents/MacOS/recap-core:local.recap.worker"; do
  codesign --verify --deep --strict \
    -R="identifier \"${part#*:}\" and certificate leaf = H\"$signer\"" "$unpacked/${part%%:*}" ||
    fail "${part%%:*} is not signed by your Recap certificate."
done
# macOS would treat a throwaway build as a new app and ask for permissions again.
info=$(codesign -dvv "$app" 2>&1)
if [[ "$info" == *Signature=adhoc* ]]; then
  fail "this is a RECAP_ADHOC build. Run ./build.sh without it."
fi
refuse_busy() {
  if busy; then fail "Recap is running. Quit it from its menu, then run ./install.sh again." 3; fi
}
refuse_busy
[[ ! -L "$target" ]] || fail "$target is a symbolic link."
if [[ -e "$target" ]]; then
  id=$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist") || id=
  [[ "$id" == local.recap.macos ]] || fail "$target is another app."
  codesign --verify \
    -R="identifier \"local.recap.macos\" and certificate leaf = H\"$signer\"" "$target" ||
    fail "$target is not signed by your Recap certificate. Move it away first."
fi
# Created after unpacking, so it is new and empty whatever the archive contained.
backup=$(mktemp -d "$stage/backup.XXXXXXXX")
previous="$backup/previous.app"
# The checks above take a while and Recap may have been opened meanwhile.
refuse_busy
if [[ -e "$target" ]]; then
  # Set first: a signal during mv is handled before the next line would run.
  moved=1
  mv "$target" "$previous" || fail "could not move the installed Recap aside."
fi
# mv would put the app inside an existing folder. On failure finish restores the old app.
[[ ! -e "$target" && ! -L "$target" ]] || fail "$target appeared during the installation."
mv "$app" "$target" || fail "could not write to $apps."
installed=1
echo "Installed $target $(plutil -extract CFBundleShortVersionString raw "$target/Contents/Info.plist")"
