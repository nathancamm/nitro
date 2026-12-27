#!/usr/bin/env bash
set -uo pipefail
bad=0; H=crates/ardia-app/src/plugins/v3/hot_reload
t() { timeout 900 cargo test --locked -p ardia-app --lib -- hot_reload > /tmp/t.txt 2>&1; echo "row: $1: $(grep '^test result' /tmp/t.txt | cut -c1-70)"; grep -E "^error|FAILED$|panicked|was missed|for nothing|left: |right: |assertion" -A2 /tmp/t.txt | cut -c1-200 | head -${2:-14} | sed 's/^/row:   /'; }
if [ "$(uname)" != Linux ]; then for i in 1 2 3; do t "Windows, run $i" 40; grep -q "^test result: ok" /tmp/t.txt || bad=1; done; exit $bad; fi
bash probe-held/whole.sh || bad=1
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
  t "FAULT $1"; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k "$2"; }
if [ "${FAULTS:-0}" = 1 ]; then
f "nothing is compared, as on main" $H/mod.rs '(prints, self.missed_since_the_start(id, dir))' '{ let _ = self.missed_since_the_start(id, dir); (prints, Vec::<String>::new()) }'
f "extensions are not looked at" $H/mod.rs '&& loaded.may_have_missed(dir, pillars.manifest())' '&& loaded.may_have_missed(dir, pillars.manifest()) && dir.as_os_str().is_empty()'
f "page styles are not noted" crates/ardia-app/src/plugins/v3/scripts.rs '            loaded
                .page_asset(dir, relative)' '            Loaded::default()
                .page_asset(dir, relative)'
f "missing files are not noted" $H/loaded.rs 'self.source.exists(path) || self.read(path).is_some()' 'self.source.exists(path)'
f "read first, note later" $H/loaded.rs '        let mut files = self.0.files.lock();
        let held = read();' '        let held = read();
        let mut files = self.0.files.lock();'
fi
b=$(cargo test --locked -p ardia-app --lib --no-run 2>&1 | grep -oE 'target/[^)]*' | tail -1); n=0; k=0; cp "$b" /tmp/app-tests; (cd crates/ardia-app; for i in $(seq 12); do for j in 1 2 3 4; do (timeout 120 /tmp/app-tests hot_reload official_update command_line_stays > /tmp/r-$i-$j.txt 2>&1; echo $? > /tmp/r-$i-$j.rc) & done; wait; done)
echo "row: hot reload and update tests, 4 at a time: $(grep -L '^0' /tmp/r-*.rc | wc -l) of $(ls /tmp/r-*.rc | wc -l) runs failed"; grep -hE "FAILED$|panicked" -A3 /tmp/r-*-*.txt | cut -c1-200 | sort | uniq -c | sort -rn | head -12 | sed 's/^/row:   /'; [ -z "$(grep -L '^0' /tmp/r-*.rc)" ] || bad=1; exit $bad
