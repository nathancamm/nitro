#!/usr/bin/env bash
set -uo pipefail
bad=0; S=crates/ardia-app/src/extensions/changes/search_engines.rs
cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -20 /tmp/f.txt | sed 's/^/row:   /'; bad=1; }
node --test apps/browser/src/boundaries.test.mjs > /tmp/b.txt 2>&1; echo "row: boundaries test exit $? $(grep -E '^(ℹ|#) (pass|fail)' /tmp/b.txt | tr '\n' ' ')"
show() { echo "row: $1: $(grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}')"; grep -E "^error|FAILED$|panicked" -A8 /tmp/t.txt | head -50 | cut -c1-200 | sed 's/^/row:   /'; }
cargo test --locked --no-fail-fast -p ardia-app --lib --test integration > /tmp/t.txt 2>&1 || bad=1; show "all ardia-app lib and integration tests"
grep -qE "^error: could not compile" /tmp/t.txt && { echo "row: DOES NOT COMPILE"; exit 1; }
bash probe-held/lint.sh
t() { timeout 420 cargo test --locked -p ardia-app --lib -- search_engines > /tmp/t.txt 2>&1; show "$1"; }
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
  t "FAULT $1" | cut -c1-170 | head -8; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k "$2"; }
f "any address with %s is kept" $S '|| !valid_search_template(&url)' '|| !url.contains("%s")'
f "any suggestion address with %s is kept" $S '.filter(|url| valid_search_template(url))' '.filter(|url| url.contains("%s"))'
f "a failed profile lookup is not tried again" $S 'return self.read_again(profile, read);' 'return;'
t "as it is"; grep -q "^test result: ok" /tmp/t.txt || bad=1; exit $bad
