#!/usr/bin/env bash
# A10 film captures: Godot Movie Maker, 3840x2160 MJPEG at 30 fps, from the
# isolated capture clone (../a10-capture: config/name downfall-a10-capture,
# 4K window override, mjpeg_quality 0.95) with its own APPDATA.
# Usage: bash capture.sh <clip> <max-frames> [seed]
set -u
clip="$1"; cap="$2"; seed="${3:-1729}"
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
export APPDATA="$(cygpath -m "$root/scratch-capture-home")"
raw="${RAW:-/e/CSYE7370-a10/raw}"
mkdir -p "$raw"
out="$raw/$clip.avi"
log="$raw/$clip.log"
"$root/Godot_v4.7.2-stable_win64_console.exe" --path "$root/a10-capture" \
	--script res://tests/capture_a10_film.gd \
	--write-movie "$(cygpath -m "$out")" --fixed-fps 30 --quit-after "$cap" \
	-- "$clip" "$seed" --records > "$log" 2>&1
status=$?
udir="$root/scratch-capture-home/Godot/app_userdata/downfall-a10-capture"
cp "$udir/$clip-inputs.jsonl" "$raw/" 2>/dev/null
echo "$clip exit $status; $(grep -c '"ok":false' "$log") failed expects; $(ls -la "$out" 2>/dev/null | awk '{print $5}') bytes"
