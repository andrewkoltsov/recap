#!/bin/bash
# Builds, then installs into Applications. If Recap is running, waits until it and its
# worker have ended, then installs. Never quits Recap itself. Ctrl+C stops waiting.
set -euo pipefail
cd "$(dirname "$0")"
zip=build/Recap-app.zip
fail() { echo "Not installed: $*" >&2; exit 1; }
[[ $# -eq 0 ]] || fail "dev.sh takes no arguments."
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
checksum() { /usr/bin/shasum -a 256 <"$zip"; }

./build.sh
built=$(checksum)
while :; do
  # Another build may have replaced the file during the wait.
  now=$(checksum) || now=
  [[ "$now" == "$built" ]] || fail "$zip is no longer the build made by this run."
  code=0
  ./install.sh "$zip" || code=$?
  [[ $code == 3 ]] || exit "$code"
  echo "Waiting for Recap to quit, then installing. Press Ctrl+C to cancel."
  trap 'echo; echo "Cancelled, not installed. The build is in $zip. Run ./install.sh later." >&2; exit 130' INT
  sleep 2
  while busy; do sleep 2; done
  trap - INT
done
