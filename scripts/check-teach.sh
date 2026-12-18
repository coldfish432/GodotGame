#!/usr/bin/env bash
cd "$(dirname "$0")/.."
bad=0
for p in starter solution; do
 for f in teach/$p/tests/ex*.gd; do
  GODOT_PROJECT=teach/$p bash scripts/run-test.sh "${f##*/}" 60 45
  code=$?
  log="logs/${p}_$(basename "$f" .gd)_60fps.log"
  if grep -Eq 'SCRIPT ERROR|^ERROR:|SHADER ERROR' "$log"; then bad=1; fi
  if [[ $p == starter ]]; then
   [[ $code == 1 ]] && grep -q '^FAIL:' "$log" || bad=1
  else
   [[ $code == 0 ]] && grep -q '^PASS' "$log" && ! grep -q '^FAIL:' "$log" || bad=1
  fi
 done
done
exit $bad
