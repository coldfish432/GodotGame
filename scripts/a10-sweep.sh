#!/usr/bin/env bash
# scripts/a10-sweep.sh [jobs]  — the A10 full sweep.
# Runs, through scripts/run-test.sh (scratch APPDATA, fails on SCRIPT/SHADER
# ERROR), every headless suite tests/run_all.ps1 lists, in real time as
# run_all runs them, plus every A9/A10 suite at --fixed-fps 60 (their time
# contract). Before and after, it lists the player's real save folder and
# fails if anything in it changed (CHANGE-BRIEF F1).
# Summary: logs/sweep/summary.txt (one line per suite: verdict, seconds).
set -u
cd "$(dirname "$0")/.."
jobs="${1:-12}"
mkdir -p logs/sweep
# The real user folder, and the folder its save_folder.txt moves the saves to.
real="$(cygpath -u "$APPDATA")/Godot/app_userdata/downfall-godot"
dirs=("$real")
[ -f "$real/save_folder.txt" ] && dirs+=("$(cygpath -u "$(tr -d '\r\n' < "$real/save_folder.txt")")")
snap() {
	for d in "${dirs[@]}"; do
		echo "## $d"
		if [ -d "$d" ]; then (cd "$d" && find . -type f -printf '%p %s %T@\n' | sort); else echo "(none)"; fi
	done
}
snap > logs/sweep/real_saves_before.txt

daily=$(sed -n '/^\$headlessSuites/,/)\r\?$/p' tests/run_all.ps1 | grep -o "'test_[a-z0-9_]*'" | tr -d "'")
a10=$(cd tests && ls test_a9_*.gd test_a7_pins.gd test_records.gd test_save_rules.gd test_menu_keyboard.gd audit_a10_save_chase.gd | sed 's/\.gd$//')

run_one() {
	suite="$1"; mode="$2"
	start=$(date +%s)
	TEST_TIMEOUT=1500 bash scripts/run-test.sh "$suite.gd" "$mode" > "logs/sweep/$suite.out" 2>&1
	status=$?
	# run_all also counts a printed FAIL line as a failure.
	if [ $status -eq 0 ] && grep -q '^FAIL ' "logs/sweep/$suite.out"; then status=1; fi
	printf '%-28s %-8s %-6s %5ss\n' "$suite" "$mode" "$([ $status -eq 0 ] && echo ok || echo "FAIL($status)")" "$(( $(date +%s) - start ))"
}
export -f run_one
started=$(date +%s)
{ for s in $daily; do echo "$s realtime"; done; for s in $a10; do echo "$s 60"; done; } \
	| xargs -P "$jobs" -L 1 bash -c 'run_one "$0" "$1"' | tee logs/sweep/summary.unsorted
sort logs/sweep/summary.unsorted > logs/sweep/summary.txt
rm -f logs/sweep/summary.unsorted

snap > logs/sweep/real_saves_after.txt
total=$(wc -l < logs/sweep/summary.txt)
failed=$(grep -c 'FAIL(' logs/sweep/summary.txt)
if cmp -s logs/sweep/real_saves_before.txt logs/sweep/real_saves_after.txt; then saves="unchanged"; else saves="CHANGED"; fi
echo "$total suites in $(( $(date +%s) - started )) s, $failed failed; real save folder $saves" | tee -a logs/sweep/summary.txt
[ "$failed" -eq 0 ] && [ "$saves" = unchanged ]
