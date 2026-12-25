#!/bin/sh
# Run the numbered benchmark cases on a disposable server and Chrome profile.
set -eu
cd "$(dirname "$0")"
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
lean="${LEAN_BIN:-lean}"
if ! command -v "$lean" >/dev/null 2>&1; then
  echo 'Set LEAN_BIN to the Lean 4 executable.' >&2
  exit 1
fi
if [ ! -x "${BLINDLY4_BIN:-../blindly4/.build/release/blindly4}" ]; then
  git -C ../.. submodule update --init --recursive
  ../blindly4/macos/build.sh
fi
export LEAN_PATH="$build${LEAN_PATH:+:$LEAN_PATH}"
export CASE="${CASE:-24/}"
compiler=$(dirname "$(command -v "$lean")")/leanc
if [ -x "$compiler" ]; then
  for mod in core platform preps; do
    "$lean" -o "$build/$mod.olean" -c "$build/$mod.c" "$mod.lean"
  done
  "$lean" -c "$build/tests.c" tests.lean
  "$compiler" -O1 "$build/core.c" "$build/platform.c" "$build/preps.c" "$build/tests.c" -o "$build/journeys"
  "$build/journeys"
else
  for mod in core platform preps; do
    "$lean" -o "$build/$mod.olean" "$mod.lean"
  done
  "$lean" --run tests.lean
fi
