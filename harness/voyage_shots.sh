#!/usr/bin/env bash
# One part's pictures: harness/voyage_shots.sh <part>. Runs tests/voyage/<part>_shots.gd in a window; it saves to
# OS.get_environment("SHOTS") and quits. Only one runs at a time on this computer: others wait for the lock.
set -u
export SPACE_NO_STEAM=1
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
P="${1:?part name}"; OUT="$ROOT/harness/runs/voyage-$P"; mkdir -p "$OUT"
export SHOTS="$(cygpath -m "$OUT")"
LOCK="$HOME/AppData/Local/Temp/space_shots.lock"
for i in $(seq 1 90); do mkdir "$LOCK" 2>/dev/null && break; [ -n "$(find "$LOCK" -maxdepth 0 -mmin +4 2>/dev/null)" ] && rmdir "$LOCK"; sleep 2; done
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
nice timeout 90 "$GODOT" --path "$ROOT" --resolution 1280x720 --position 40,40 -s "res://tests/voyage/${P}_shots.gd" 2>&1 | grep -E 'SCRIPT ERROR|Parse Error|SHADER ERROR|ERROR:|^SHOT' | sort | uniq -c | head -20
ls -la "$OUT"/*.png 2>/dev/null
