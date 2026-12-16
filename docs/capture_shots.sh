#!/bin/bash
# Capture every screenshot mode into docs/screens/ (dev helper, not shipped logic).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -n "${GODOT_EXE:-}" ]; then
  G="$GODOT_EXE"
elif command -v godot4 >/dev/null 2>&1; then
  G="$(command -v godot4)"
elif command -v godot >/dev/null 2>&1; then
  G="$(command -v godot)"
else
  echo "ERROR: set GODOT_EXE to a Godot 4 executable, or add godot4/godot to PATH." >&2
  exit 2
fi
OUT="$ROOT/docs/screens"
mkdir -p "$OUT"
"$G" --headless --path "$ROOT" --import >/dev/null 2>&1 || {
  echo "FAIL import (run '$G --headless --path \"$ROOT\" --import' to see the error)" >&2
  exit 1
}
shoot() {
  local flag="$1"; local name="$2"
  rm -f "$OUT/shot.png"
  "$G" --path "$ROOT" -- "$flag" >"${TMPDIR:-/tmp}/core_echo_shot_out.txt" 2>"${TMPDIR:-/tmp}/core_echo_shot_err.txt"
  if [ -f "$OUT/shot.png" ]; then
    mv "$OUT/shot.png" "$OUT/$name.png"
    echo "OK   $flag -> docs/screens/$name.png"
  else
    echo "FAIL $flag"
    tail -5 "${TMPDIR:-/tmp}/core_echo_shot_err.txt"
  fi
}
shoot --gallery gallery
shoot --fx fx
shoot --shot combat
shoot --cards cards
shoot --meta meta
shoot --death death
