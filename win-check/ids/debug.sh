#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
python3 win-check/ids/debug.py || exit 1
cargo test --locked -p ardia-sync --lib -- a_folder_with_another_name_and_other_pages --nocapture 2>&1 | grep -vE 'Compiling|^\s*$' | cut -c1-260 > /tmp/tell.txt
awk '/TELL changed/{p=1} p' /tmp/tell.txt | head -330; grep -A12 -E '^error' /tmp/tell.txt | head -40; exit 0
