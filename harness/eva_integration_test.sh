#!/usr/bin/env bash
# Headless: Begin -> airlock -> EVA -> mine -> dock -> back inside. Exit 0 pass.
set -u
export SPACE_NO_STEAM=1
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
[ -x "$GODOT" ] || { echo "Godot not found: $GODOT"; exit 2; }
LOG="$ROOT/harness/runs/eva_integration_test.log"; mkdir -p "$ROOT/harness/runs"
timeout 300 "$GODOT" --headless --path "$ROOT" -s res://tests/eva_integration_test.gd > "$LOG" 2>&1
CODE=$?
grep -E '^(PASS|FAIL) |HARNESS_RESULT|^ice ' "$LOG"
if grep -qE 'SCRIPT ERROR|Parse Error' "$LOG"; then grep -E 'SCRIPT ERROR|Parse Error' "$LOG" | head; exit 1; fi
grep -q '^HARNESS_RESULT PASS' "$LOG" && [ "$CODE" -eq 0 ] && { echo "RESULT: PASS"; exit 0; }
echo "RESULT: FAIL"; exit 1
