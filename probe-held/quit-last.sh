#!/usr/bin/env bash
set -uo pipefail
bad=0; cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; bad=1; }
cargo test --locked -p ardia-app --lib -- plugins:: coordinator::quit hosted_desktop folder_watch hosts > /tmp/t.txt 2>&1 || bad=1; echo "row: plugin, quit and watcher tests: $(grep '^test result' /tmp/t.txt | cut -c1-80)"; grep -E "^error|FAILED$|panicked" -A6 /tmp/t.txt | head -30 | cut -c1-200 | sed 's/^/row:   /'
bash probe-held/lint.sh; exit $bad
