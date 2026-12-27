#!/usr/bin/env bash
bash win-check/deleted/core.sh; a=$?
bash win-check/deleted/android.sh; b=$?
echo "both: core=$a android=$b"; exit $((a+b > 0))
