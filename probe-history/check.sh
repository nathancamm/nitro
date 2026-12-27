#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
git rm -rqf probe-*; bad=0; S=crates/ardia-webkit/src/page_safety/saved_lists.rs; P=crates/ardia-webkit/src/page_safety.rs
sum() { grep -h '^test result' "$1" | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}'; }
cargo test --locked --no-fail-fast -p ardia-webkit --lib > /tmp/t.txt 2>&1; c=$?; echo "row: tests exit $c: $(sum /tmp/t.txt)"
[ $c = 0 ] || { bad=1; grep -E "^error|FAILED$|panicked|^warning: unused" -A9 /tmp/t.txt | head -60 | cut -c1-220 | sed 's/^/row:   /'; grep -q "^error" /tmp/t.txt && exit 1; }
B=$(grep -oE 'Running unittests [^(]*\(([^)]*)\)' /tmp/t.txt | sed -E 's/.*\((.*)\)/\1/' | head -1); [ -x "$B" ] || { echo 'row: no test program'; bad=1; }; s=$(python3 -c 'import time;print(time.time())'); "$B" every_order_of_saves > /dev/null 2>&1; python3 -c "import time;print('row: every order takes %.1f s' % (time.time()-$s))"
for i in 1 2 3 4 5; do (for n in 1 2 3 4; do "$B" history_tests saved_lists; done) > /tmp/r$i.txt 2>&1 & done; wait; echo "row: twenty runs, five at once: $(for i in 1 2 3 4 5; do sum /tmp/r$i.txt; done | sort | uniq -c | tr '\n' ';')"; grep -h "FAILED$\|panicked" -A3 /tmp/r?.txt | head -12 | sed 's/^/row:   /'
fault() { local name=$1 file=$2 from=$3 to=$4; cp "$file" /tmp/k; python3 - "$file" "$from" "$to" <<'Q' || { echo "row: the fault didn't apply: $name"; bad=1; return; }
import sys
p,a,b=sys.argv[1:]; s=open(p,encoding='utf-8').read(); assert s.count(a)==1,s.count(a); open(p,"w",encoding='utf-8').write(s.replace(a,b))
Q
cargo test --locked -p ardia-webkit --lib -- --test-threads=1 history_tests saved_lists > /tmp/f.txt 2>&1; echo "row: -- $name: $(sum /tmp/f.txt)"; grep "FAILED$" /tmp/f.txt | sort -u | sed -E 's/^test (.*::)?([a-z_0-9]+) .*/row:      fails: \2/'; grep -q "^test result: FAILED" /tmp/f.txt || { bad=1; echo "row:      NOT NOTICED"; grep "^error" -A6 /tmp/f.txt | head -12 | sed 's/^/row:   /'; }; cp /tmp/k "$file"; }
fault "files dated by their write, as before" $S "file.set_modified(saved)" "{ let _ = saved; Ok::<(), std::io::Error>(()) }"
fault "no retry after a write that works" $P "if room && let" "if false && room && let"
fault "no retry at quit" $P "if matches!(job, HistoryJob::Flush(_)) {" "if false && matches!(job, HistoryJob::Flush(_)) {"
fault "a waiting list counts as saved" $P "&& backlog.waiting.is_empty()" ""
fault "a recovered list still counts as failed" $S "lost = dropped || (result.is_err() && kept.is_none());" "lost = dropped || result.is_err();"
fault "a list too big for a file is tried again" $S "(result.is_err() || kept.generation != generation)" "true"
fault "a kept list is not written after a clear" $S "(result.is_err() || kept.generation != generation)" "result.is_err()"
fault "a list dropped for room goes unreported" $S "            dropped = true;" "            dropped = false;"
scripts/gpui-checks.sh --crates ardia-webkit,ardia-app fmt lint clippy > /tmp/l.txt 2>&1; c=$?; echo "row: format, lint and clippy exit $c"; [ $c = 0 ] || { bad=1; grep -nE "^error|exceeds|✖|^Diff" -A8 /tmp/l.txt | head -40 | cut -c1-220 | sed 's/^/row:   /'; }
exit $bad
