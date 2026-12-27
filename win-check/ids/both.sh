#!/usr/bin/env bash
cp crates/ardia-sync/src/adapters/pinned/{ids,old_key_tests}.rs /tmp/
bash win-check/ids/apart.sh; a=$?
cp /tmp/{ids,old_key_tests}.rs crates/ardia-sync/src/adapters/pinned/
bash win-check/ids/move.sh; b=$?; echo "both: apart=$a move=$b"; exit $(( (a+b) > 0 ))
