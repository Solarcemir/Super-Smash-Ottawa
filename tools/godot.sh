#!/usr/bin/env bash
# Runs Godot for the Riven project, one process at a time.
# Every agent must go through this script: there is one GPU, 16 GB of RAM,
# and a shared import cache (game/.godot) that breaks if two imports overlap.
#
# Usage (from anywhere):
#   tools/godot.sh import                       # import new/changed assets, then exit
#   tools/godot.sh run [res://scene.tscn] [godot flags] -- [cli args]
#       e.g. tools/godot.sh run res://world/forest_level.tscn --resolution 960x540 -- --shot=../shots/world_a.png
#   tools/godot.sh raw [godot flags]            # anything else (export, --script, ...)
# Paths in cli args are relative to game/ (so ../shots/x.png lands in Riven/shots).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Godot 4.7.2 installed by tools/setup.py into tools/godot/. Override with GODOT_BIN=/path/to/godot.
if [ -n "$GODOT_BIN" ]; then
  GODOT="$GODOT_BIN"
else
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) GODOT="$ROOT/tools/godot/Godot_v4.7.2-stable_win64_console.exe" ;;
    Darwin*)              GODOT="$ROOT/tools/godot/Godot.app/Contents/MacOS/Godot" ;;
    *)                    GODOT="$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64" ;;
  esac
fi
if [ ! -x "$GODOT" ] && [ ! -f "$GODOT" ]; then
  echo "[godot.sh] Godot not found at $GODOT — run: python tools/setup.py" >&2
  exit 1
fi
LOCK="$ROOT/tools/.godot_lock"

waited=0
until mkdir "$LOCK" 2>/dev/null; do
  # Break a stale lock (holder crashed) after 10 minutes.
  if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +10 2>/dev/null)" ]; then
    echo "[godot.sh] breaking stale lock" >&2
    rmdir "$LOCK" 2>/dev/null
    continue
  fi
  if [ $((waited % 30)) -eq 0 ]; then echo "[godot.sh] waiting for another Godot run to finish..." >&2; fi
  waited=$((waited + 1))
  sleep 1
done
echo "$$ $(date +%T) $*" > "$LOCK/owner"
trap 'rm -rf "$LOCK"' EXIT

cd "$ROOT/game" || exit 1
mode="$1"; shift || true
case "$mode" in
  import)
    # Strip colors and progress lines; keep errors/warnings and the last lines.
    "$GODOT" --headless --path . --import "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' \
      | grep -vE '^\s*$|^\[ *[0-9]+% \]|^\[ DONE \]' | tail -n 40
    echo "[godot.sh] import finished"
    ;;
  run)
    # Make sure imports are current before running (fast when nothing changed).
    "$GODOT" --headless --path . --import >/dev/null 2>&1
    "$GODOT" --path . "$@"
    ;;
  raw)
    "$GODOT" --path . "$@"
    ;;
  *)
    echo "usage: tools/godot.sh import | run [scene] [flags] -- [cli args] | raw [flags]" >&2
    exit 2
    ;;
esac
