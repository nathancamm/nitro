#!/usr/bin/env bash
set -uo pipefail
H=crates/ardia-app/src/plugins/v3/hot_reload; python3 - $H <<'Q' || { echo "row: DOESN'T FIT"; exit 1; }
import sys
h=sys.argv[1]; p=h+'/recover_tests.rs'; s=open(p).read()
def r(a,b):
    global s
    assert s.count(a)==1,(a,s.count(a)); s=s.replace(a,b)
r("            runs_what_was_saved(saved, moment);\n",'            let ran = std::panic::catch_unwind(|| runs_what_was_saved(saved, moment)).is_ok();\n            println!("case: {saved:?} {moment:?}: {}", if ran { "yes" } else { "no" });\n')
r('        assert!(manager.is_running(WHOLE), "the fix in {broken} was missed");\n','        println!("case: fix in {broken} after a failed start: {}", if manager.is_running(WHOLE) { "yes" } else { "no" });\n')
open(p,'w').write(s)
Q
t() { cargo test --locked -p ardia-app --lib -- --nocapture a_save_at_any_moment a_fix_saved_before > /tmp/t.txt 2>&1; echo "row: $1: $(grep '^test result' /tmp/t.txt | cut -c1-40)"; grep -oE "case: .*" /tmp/t.txt | sed 's/^/row:   /'; grep -E "^error" -A6 /tmp/t.txt | head -10 | sed 's/^/row:   /'; }
t "with the fix"; python3 - $H <<'Q' || { echo "row: DOESN'T FIT"; exit 1; }
import sys
p=sys.argv[1]+'/mod.rs'; s=open(p).read(); a='(prints, self.missed_since_the_start(id, dir))'; assert s.count(a)==1; s=s.replace(a,'(prints, Vec::<String>::new())'); a='    fn missed_since_the_start('; assert s.count(a)==1; open(p,'w').write(s.replace(a,'    #[allow(dead_code)]\n'+a))
Q
t "without it, as on main"
