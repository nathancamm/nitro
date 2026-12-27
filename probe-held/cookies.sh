#!/usr/bin/env bash
set -uo pipefail
bad=0; S=crates/ardia-omnibox/src/suggest_request.rs; C=engine/chromium/src/chrome/browser/ardia/ac_search_suggest.cc; N=scripts/gpui-invariants/engine-requests-name-credentials.mjs
cargo fmt -p ardia-app -p ardia-omnibox -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -20 /tmp/f.txt | sed 's/^/row:   /'; bad=1; }
for n in $N scripts/gpui-invariants/suggestion-loaders-stay-put.mjs; do node --test $n > /tmp/b.txt 2>&1; r=$?; [ $r = 0 ] || { bad=1; grep -aE "Error|Chromium sends" /tmp/b.txt | head -6 | sed 's/^/row:   /'; }; echo "row: $n exit $r $(grep -aE '^(ℹ|#) (pass|fail)' /tmp/b.txt | tr '\n' ' ')"; done
P=$(node -p "require('./package.json').packageManager.split('+')[0]"); npx --yes "$P" install --frozen-lockfile --ignore-scripts --filter . > /tmp/i.txt 2>&1 || echo "row: packages didn't install"
for n in apps/browser/src/boundaries.test.mjs scripts/gpui-invariants.test.mjs apps/browser/src/conventions.test.mjs; do node --test $n > /tmp/b.txt 2>&1; r=$?; [ $r = 0 ] || { bad=1; grep -aE "^✖|Error" /tmp/b.txt | sort -u | head -8 | cut -c1-240 | sed 's/^/row:   /'; }; echo "row: $n exit $r $(grep -aE '^(ℹ|#) (pass|fail)' /tmp/b.txt | tr '\n' ' ')"; done
show() { echo "row: $1: $(grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}')"; grep -E "^error|FAILED$|panicked" -A8 /tmp/t.txt | head -50 | cut -c1-200 | sed 's/^/row:   /'; }
cargo test --locked --no-fail-fast -p ardia-omnibox -p ardia-app > /tmp/t.txt 2>&1; grep -q "^test result: FAILED" /tmp/t.txt && bad=1; show "all tests of ardia-omnibox and ardia-app"
grep -qE "^error: could not compile" /tmp/t.txt && { echo "row: DOES NOT COMPILE"; exit 1; }
scripts/gpui-checks.sh --crates ardia-omnibox,ardia-app,ardia-mobile lint clippy > /tmp/l.txt 2>&1; r=$?; echo "row: lint and clippy exit $r"; [ $r = 0 ] || { bad=1; grep -nE "error" -A7 /tmp/l.txt | head -40 | cut -c1-220 | sed 's/^/row:   /'; }
t() { { timeout 420 cargo test --locked -p ardia-omnibox --lib -- suggest_request; timeout 420 cargo test --locked -p ardia-app --test integration -- suggestions; } > /tmp/t.txt 2>&1; show "$1"; }
swap() { python3 - "$@" <<'Q'
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
}
f() { cp "$2" /tmp/k; swap "$2" "$3" "$4" || { echo "row: DOESN'T FIT $1"; bad=1; return; }; t "FAULT $1" | cut -c1-170 | head -9; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k "$2"; }
f "an extension's engine gets cookies, as before" $S 'self.extension.is_none())' '{ let _ = self.extension.is_none(); true })'
f "a provider gets cookies, as before" $S 'SuggestRequest::new(url, false)' 'SuggestRequest::new(url, true)'
f "typed words may stay behind a #, as before" $S '!before_query.contains('"'#'"')' '!before_query.is_empty() || true'
f "the app always asks for cookies" crates/ardia-app/src/ntp_extras.rs '"cookies": request.sends_cookies()' '"cookies": request.sends_cookies() || true'
n() { cp "$2" /tmp/k; swap "$2" "$3" "$4" || { echo "row: DOESN'T FIT $1"; bad=1; return; }; node --test $N > /tmp/b.txt 2>&1 && { echo "row: guard NOT NOTICED: $1"; bad=1; } || echo "row: guard noticed: $1"; cp /tmp/k "$2"; }
n "the loader before this change" $C $'    request->credentials_mode =\n        cookies ? network::mojom::CredentialsMode::kInclude\n                : network::mojom::CredentialsMode::kOmitBug_775438_Workaround;\n' ''
n "the engine sends cookies unless told not to" $C 'call.Bool("cookies")' 'call.Bool("cookies", true)'
t "as it is"; grep -q "^test result: FAILED" /tmp/t.txt && bad=1; exit $bad
