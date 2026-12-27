#!/usr/bin/env bash
bash win-check/ids/run.sh 600; a=$?
echo "tests and comparison exit $a"; [ $a = 0 ] || exit $a
bash film/run.sh "$1"
