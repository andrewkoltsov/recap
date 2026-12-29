#!/bin/bash
# Every check that needs no model, microphone or signing certificate. GitHub Actions runs
# the same script. Run it with: bash ci.sh
# It leaves a throwaway ad hoc build in build/, which install.sh refuses.
set -euo pipefail
cd "$(dirname "$0")"
fail() { echo "Check failed: $*" >&2; exit 1; }
[[ $# -eq 0 ]] || fail "ci.sh takes no arguments."
python3 -c 'import tomllib' 2>/dev/null || fail "audit.py needs Python 3.11 or later."
export RECAP_ADHOC=1
export MACOSX_DEPLOYMENT_TARGET=15.0

echo "== Dependencies"
# Includes packages that are only in the lock file. audit.py checks those too.
cargo fetch --locked
export CARGO_NET_OFFLINE=true

echo "== Format"
# src/echo.rs is the one known exception: its word tables are laid out by hand. Reading
# from standard input keeps rustfmt out of child modules, like skip_children, which stable
# Rust does not support. A new source file is checked automatically.
for file in src/*.rs; do
  [[ "$file" != src/echo.rs ]] || continue
  rustfmt --edition 2021 <"$file" | diff -u "$file" - || fail "$file is not formatted."
done

echo "== Lint"
# A separate folder, so that lint never mixes with the release build. The only allowed
# lint is for a closure in the tests of src/echo.rs. The app itself has no exceptions.
lint="${CARGO_TARGET_DIR:-target}/lint"
cargo clippy --locked --target-dir "$lint" -- -D warnings
cargo clippy --locked --target-dir "$lint" --tests -- -D warnings -A clippy::redundant_closure

echo "== Build and Rust tests"
bash build.sh

echo "== Swift tests"
work=$(mktemp -d "${TMPDIR:-/tmp}/recap-ci.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
swiftc Language.swift Audio.swift StopTests.swift -o "$work/stop-tests"
"$work/stop-tests"
swiftc -O Language.swift Models.swift ModelTests.swift -o "$work/model-tests"
"$work/model-tests" "$work/check"
# Uses a disposable profile. Needs a logged-in macOS session, but no permissions or model.
build/Recap-smoke.app/Contents/MacOS/Recap

echo "== License inventory"
python3 audit.py
# worker-objects.txt depends on the compiler, so it may differ between machines.
if git ls-files --error-unmatch Notices.txt licenses/cargo.csv licenses/cargo-tree.txt >/dev/null 2>&1; then
  git diff --exit-code -- Notices.txt licenses ':(exclude)licenses/worker-objects.txt' ||
    fail "the license inventory is out of date. Review the changes made by audit.py."
elif [[ -n "${CI:-}" ]]; then
  fail "the license inventory is not tracked by git."
else
  echo "Skipped the comparison: the inventory is not tracked by git here."
fi
echo "OK · all checks"
