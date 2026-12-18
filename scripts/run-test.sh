#!/usr/bin/env bash
# scripts/run-test.sh <test-file.gd> <fps|realtime> [timeout-seconds]
# The Assignment 9 course wrapper (it takes GODOT_PROJECT), adapted to this
# repository for Assignment 10:
#   ./scripts/run-test.sh test_guards.gd 60
#   GODOT_PROJECT=teach/solution ./scripts/run-test.sh ex1_activation.gd 60
# - The game is the repository root; Godot is not on PATH, so GODOT defaults to
#   the console build one folder up (D:\CSYE 7370).
# - Logs: logs/<test>_<tag>.log for the game, logs/<project>_<test>_<tag>.log
#   for the teaching projects. TEST_TIMEOUT applies when no third argument.
# - Save isolation (A10 save rules): on Windows user:// lives under %APPDATA%,
#   so every run points APPDATA at ../scratch-home unless RUN_TEST_REAL_APPDATA=1.
#   tests/test_save_rules.gd asserts OS.get_user_data_dir() is under it.
# - ../evidence is created first: older suites write there (a fresh clone passes).
# - A run fails on a non-zero exit or any SHADER ERROR / SCRIPT ERROR /
#   "Failed loading resource" line in its log.
set -o pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(cd .. && pwd)/Godot_v4.7.2-stable_win64_console.exe}"
project="${GODOT_PROJECT:-.}"
mkdir -p logs ../evidence
if [ "${RUN_TEST_REAL_APPDATA:-0}" != "1" ]; then
	mkdir -p ../scratch-home
	export APPDATA="$(cygpath -m "$(cd ../scratch-home && pwd)")"
fi
if [ "$2" = "realtime" ]; then
	fps_args=(); tag="realtime"
else
	fps_args=(--fixed-fps "$2"); tag="${2}fps"
fi
if [ "$project" = "." ]; then prefix=""; else prefix="$(basename "$project")_"; fi
log="logs/${prefix}$(basename "$1" .gd)_${tag}.log"
timeout "${3:-${TEST_TIMEOUT:-120}}" "$GODOT" --headless "${fps_args[@]}" --path "$project" --script "res://tests/$1" 2>&1 | tee "$log"
status=$?
if grep -qE "SHADER ERROR|SCRIPT ERROR|Failed loading resource" "$log"; then status=1; fi
exit $status
