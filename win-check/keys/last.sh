#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
bash win-check/keys/measure.sh 2000
echo "== planted faults"; python3 win-check/keys/counter.py; c=$?
echo "results: counter=$c"; exit $c
