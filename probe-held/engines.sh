#!/usr/bin/env bash
set -uo pipefail
bad=0; S=crates/ardia-app/src/extensions/changes/search_engines.rs
cargo fmt -p ardia-app -p ardia-state -p ardia-ui -p ardia-webkit -p ardia-omnibox -p ardia-engine -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -20 /tmp/f.txt | sed 's/^/row:   /'; bad=1; }
show() { echo "row: $1, $(uname | cut -c1-6): $(grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p" passed, "f" failed"}')"; grep -E "^error|FAILED$|panicked" -A8 /tmp/t.txt | head -60 | cut -c1-200 | sed 's/^/row:   /'; }
cargo test --locked --no-fail-fast -p ardia-app -p ardia-state -p ardia-ui -p ardia-omnibox -p ardia-engine > /tmp/t.txt 2>&1 || { grep -E '^ +.-p ' /tmp/t.txt | grep -vq -- "--test shots" && bad=1; grep -q "^test result: FAILED" /tmp/t.txt && bad=1; }; show "all tests of five crates"
grep -qE "^error: could not compile" /tmp/t.txt && { echo "row: DOES NOT COMPILE"; exit 1; }
[ "$(uname)" = Linux ] || exit $bad
scripts/gpui-checks.sh --crates ardia-app,ardia-state,ardia-ui,ardia-omnibox,ardia-engine lint clippy > /tmp/l.txt 2>&1; r=$?; echo "row: lint and clippy exit $r"; [ $r = 0 ] || { bad=1; grep -nE "error" -A7 /tmp/l.txt | head -50 | cut -c1-220 | sed 's/^/row:   /'; }
t() { { timeout 420 cargo test --locked -p ardia-app --lib -- search_engines; timeout 420 cargo test --locked -p ardia-app --test integration -- search_engine extension_was_removed failed_read selection_search page_menu; timeout 420 cargo test --locked -p ardia-state --test integration -- extension_search_engines; } > /tmp/t.txt 2>&1; show "$1"; }
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
  t "FAULT $1" | cut -c1-170 | head -9; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k "$2"; }
f "nothing is read after a change" crates/ardia-app/src/extensions/changes.rs '        self.extension_search_engines_changed(profile_filter);' ''
f "an older reply still counts" $S 'reads.is_some_and(|reads| reads.is_latest(read))' '{ let _ = reads.map(|reads| reads.is_latest(read)); true }'
f "a failed read is not tried again" $S 'reads.and_then(|reads| reads.failed(read))' 'reads.and_then(|reads| reads.failed(read)).filter(|_| false)'
f "the page menu forgets the earlier choice" crates/ardia-app/src/selection_search.rs 'state.chosen_search_engine(&engines)' 'ardia_state::omnibox::engines::engine_by_id(&engines, &settings.search_engine)'
f "folders are compared as text" crates/ardia-state/src/actions/profile_moves.rs 'engine_profile_of_folder(&before) != engine_profile_of_folder(&after)' '{ let _ = engine_profile_of_folder; before != after }'
t "as it is"; grep -q "^test result: FAILED" /tmp/t.txt && bad=1; exit $bad
