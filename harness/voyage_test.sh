#!/usr/bin/env bash
# One part's headless test: harness/voyage_test.sh <part>   (tests/voyage/<part>_test.gd). "all" runs every one.
set -u
export SPACE_NO_STEAM=1
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
ERRORS='SCRIPT ERROR|Parse Error|SHADER ERROR|Failed to load script|Failed loading resource'
LIST="${1:?part name, or all}"; [ "$LIST" = all ] && LIST="$(ls "$ROOT/tests/voyage" | sed -n 's/_test\.gd$//p')"
nice timeout 180 "$GODOT" --headless --import --path "$ROOT" 2>&1 | grep -E "$ERRORS" | sort -u | head -20
BAD=0
for p in $LIST; do
	LOG="$(nice timeout 180 "$GODOT" --headless --path "$ROOT" -s "res://tests/voyage/${p}_test.gd" 2>&1)"
	echo "$LOG" | grep -E "^(PASS|FAIL) |HARNESS_RESULT|$ERRORS" | sort | uniq -c | sort -k2 | cut -c1-220 | tail -200
	if echo "$LOG" | grep -q '^HARNESS_RESULT PASS' && ! echo "$LOG" | grep -qE "$ERRORS"; then echo "RESULT $p: PASS"; else echo "RESULT $p: FAIL"; BAD=1; fi
done
exit $BAD
