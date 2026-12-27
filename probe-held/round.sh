#!/usr/bin/env bash
set -uo pipefail
bad=0; H=crates/ardia-app/src/plugins/v3/hot_reload; cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -20 /tmp/f.txt | sed 's/^/row:   /'; bad=1; }
cargo test --locked -p ardia-app --lib -- plugins:: > /tmp/p.txt 2>&1 || bad=1; echo "row: all plugin tests: $(grep '^test result' /tmp/p.txt | cut -c1-70)"; grep -E "^error|FAILED$|panicked" -A7 /tmp/p.txt | head -50 | cut -c1-210 | sed 's/^/row:   /'
[ "$(uname)" = Linux ] || exit $bad
bash probe-held/lint.sh
t() { timeout 420 cargo test --locked -p ardia-app --lib -- hot_reload > /tmp/t.txt 2>&1; echo "row: $1: $(grep '^test result' /tmp/t.txt | cut -c1-70)"; grep -E "^error|FAILED$|panicked" -A2 /tmp/t.txt | cut -c1-190 | head -10 | sed 's/^/row:   /'; }
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
  t "FAULT $1"; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k "$2"; }
f "a module without an extension is ignored" $H/mod.rs 'started.loaded.is_module(path)' 'started.loaded.is_module(path) && path.is_empty()'
f "official plugins are not checked again" $H/mod.rs 'plan.manifest |= started.official && !plan.is_empty();' ''
f "an official extension is staged again" $H/mod.rs 'pillars.filter(|_| !started.official)' 'pillars'
f "a reloaded plugin restarts again" $H/mod.rs 'same_watch() && same_start()' '{ let _ = same_start; same_watch() }'
t "as it is"; grep -q "^test result: ok" /tmp/t.txt || bad=1; exit $bad
