#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
for trial in 1 2 3; do
  bash scripts/run-test.sh a9_cost.gd 60 450
  cp logs/a9_cost_60fps.log "logs/a9_cost_trial$trial.log"
done
