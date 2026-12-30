#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=15.0
test "$(uname -m)" = arm64
fail() { echo "Not built: $*" >&2; exit 1; }
[[ $# -eq 0 ]] || fail "build.sh takes no arguments."
out=build
# The build replaces these files. Never write through a link or delete someone else's app.
check_output() {
  local path name id
  for path in "$out" "$out/Recap-app.zip"; do
    [[ ! -L "$path" ]] || fail "$path is a symbolic link."
  done
  for name in Recap:local.recap.macos Recap-smoke:local.recap.smoke; do
    path="$out/${name%%:*}.app"
    [[ -e "$path" || -L "$path" ]] || continue
    id=$(plutil -extract CFBundleIdentifier raw "$path/Contents/Info.plist" 2>/dev/null) || id=
    [[ ! -L "$path" && "$id" == "${name#*:}" ]] || fail "$path is not a Recap build. Move it away."
  done
}
check_output
# A stable identity keeps macOS permissions across builds. RECAP_ADHOC=1 is for
# throwaway builds only: macOS treats each of those as a new app.
if [[ "${RECAP_ADHOC:-}" = 1 ]]; then identity=-; else identity=$(./signing.sh id); fi
# Keep local account names out of panic sites and embedded C++ source paths.
export RUSTFLAGS="--remap-path-prefix=$HOME=/builder"
export CFLAGS="-ffile-prefix-map=$HOME=/builder"
export CXXFLAGS="$CFLAGS"
targetDir="${CARGO_TARGET_DIR:-target}"
mkdir -p "$targetDir"
targetDir=$(cd "$targetDir" && pwd)
cargo rustc --release --locked -- -C "link-arg=-Wl,-map,$targetDir/recap-worker.map"
cargo test --release --locked
mkdir -p "$out"
# Remove only this run's stage, also after a failure or Ctrl+C. The background compiler
# writes there, so let it end first.
stage=
cleanup() {
  trap '' HUP INT TERM
  wait || true
  [[ -z "$stage" ]] || rm -rf -- "$stage" || echo "Could not remove $stage" >&2
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
stage=$(mktemp -d "${TMPDIR:-/tmp}/recap-build.XXXXXXXX")
app="$stage/Recap.app"
bin="$app/Contents/MacOS"
res="$app/Contents/Resources"
mkdir -p "$bin" "$res"
sources=(Language.swift LanguageSmoke.swift ShutdownSmoke.swift Indicator.swift Audio.swift Models.swift ModelMenu.swift Library.swift Bridge.swift ShellTask.swift Analysis.swift App.swift RecordingControl.swift StatusIcon.swift MainMenu.swift main.swift)
flags=(-swift-version 5 -target arm64-apple-macosx15.0 -O)
swiftc "${flags[@]}" -D SMOKE "${sources[@]}" -o "$stage/smoke" &
smokeBuild=$!
swiftc "${flags[@]}" "${sources[@]}" -o "$bin/Recap"
wait $smokeBuild
cp "${CARGO_TARGET_DIR:-target}/release/recap-core" "$bin/recap-core"
cp Info.plist "$app/Contents/"
# Cargo.toml is the only place with the version. 1.2.3 becomes build 10203.
version=$(sed -n 's/^version = "\([0-9.]*\)"$/\1/p' Cargo.toml | head -1)
IFS=. read -r major minor patch <<<"$version"
plutil -insert CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -insert CFBundleVersion -string "$((major * 10000 + minor * 100 + patch))" "$app/Contents/Info.plist"
for lang in en ru; do
  plutil -lint "$lang.lproj/InfoPlist.strings"
  mkdir -p "$res/$lang.lproj"
  cp "$lang.lproj/InfoPlist.strings" "$res/$lang.lproj/"
done
cp LICENSE Notices.txt "$res/"
cp -RX licenses "$res/licenses"
cp Recap.icns "$res/"
plutil -lint "$app/Contents/Info.plist"
# The hardened runtime keeps other programs from loading code into Recap and using its
# microphone and screen recording permissions.
codesign --force --sign "$identity" --timestamp=none --options runtime --identifier local.recap.worker "$bin/recap-core"
codesign --force --sign "$identity" --timestamp=none --options runtime --entitlements Recap.entitlements "$app"
for signed in "$bin/recap-core" "$app"; do
  codesign -d --verbose "$signed" 2>&1 | grep -E 'flags=.*runtime'
done
if [[ $identity != - ]]; then
  # The requirement macOS stores with a permission must not pin this build's hash.
  codesign -d -r- "$app" 2>/dev/null | grep -i "certificate leaf = H\"$identity\""
fi
codesign --verify --deep --strict --verbose=2 "$app"
otool -L "$bin/Recap" "$bin/recap-core"
# Start clean: ditto would keep files that are no longer part of the app. Check again,
# the build took a while.
check_output
rm -rf "$out/Recap.app" "$out/Recap-smoke.app"
ditto --noextattr --norsrc "$app" "$out/Recap.app"
codesign --verify --deep --verbose=2 "$out/Recap.app"
ditto -c -k --norsrc --noextattr --keepParent "$app" "$out/Recap-app.zip"
# The tests are a separate app with another identifier and no permissions.
test="$stage/Recap-smoke.app"
cp -RX "$app" "$test"
mv "$stage/smoke" "$test/Contents/MacOS/Recap"
plutil -replace CFBundleIdentifier -string local.recap.smoke "$test/Contents/Info.plist"
codesign --force --sign - --timestamp=none --options runtime "$test"
ditto --noextattr --norsrc "$test" "$out/Recap-smoke.app"
echo "Recap.app and Recap-app.zip in $out"
