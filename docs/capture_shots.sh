#!/bin/bash
# Capture every screenshot mode into docs/screens/ (dev helper, not shipped logic).
set -u
ROOT="/d/DSH CODE/core-echo"
G="/d/DSH CODE/tools/godot/Godot4.exe"
OUT="$ROOT/docs/screens"
mkdir -p "$OUT"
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
