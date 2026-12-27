#!/usr/bin/env bash
set -uo pipefail
bad=0; cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -20 /tmp/f.txt; bad=1; }; L=crates/ardia-app/src/plugins/v3/manager_delivery.rs
t() { timeout 600 cargo test --locked -p ardia-app --lib -- command_line_stays_on_tests::an_update_ no_order_of_a_folder_read_and_an_update no_order_of_reads no_order_of_a_folder_read_a_new a_removal_cancels > /tmp/t.txt 2>&1; echo "row: $1: $(grep '^test result' /tmp/t.txt | cut -c1-70)"; grep -E "^error|FAILED$|Safe Mode waits|assertion failed|stopped while|left: " -A1 /tmp/t.txt | cut -c1-190 | head -12 | sed 's/^/row:   /'; }
cp $L /tmp/l; python3 - $L <<'Q' || { echo "row: DOESN'T FIT"; bad=1; }
import sys
p=sys.argv[1]; s=open(p).read(); a="        let turn = self.folders().replace();\n        let serial = self.lifecycle.lock();\n"; assert s.count(a)==1; open(p,"w").write(s.replace(a,"        let serial = self.lifecycle.lock();\n        let turn = self.folders().replace();\n"))
Q
t "FAULT the update waits with the lock, as on main"; grep -q "Safe Mode waits for a folder read" /tmp/t.txt || bad=1; cp /tmp/l $L
python3 - $L <<'Q' || { echo "row: DOESN'T FIT"; bad=1; }
import sys
p=sys.argv[1]; s=open(p).read(); a="        let turn = self.folders().replace();\n        let serial = self.lifecycle.lock();\n"; b="        self.invalidate_intact(name);\n        let installed = official::install_archive("; assert s.count(a)==1 and s.count(b)==1; s=s.replace(a,"        let serial = self.lifecycle.lock();\n").replace(b,"        self.invalidate_intact(name);\n        let turn = self.folders().replace();\n        let installed = official::install_archive("); open(p,"w").write(s)
Q
t "FAULT the plugin stops before the wait"; grep -q "stopped while it waits" /tmp/t.txt || bad=1; cp /tmp/l $L
python3 - $L <<'Q' || { echo "row: DOESN'T FIT"; bad=1; }
import sys
p=sys.argv[1]; s=open(p).read(); a="        let turn = self.folders().replace();\n        let _serial = self.removal_turn();\n"; assert s.count(a)==1; open(p,"w").write(s.replace(a,"        let _serial = self.removal_turn();\n        let turn = self.folders().replace();\n"))
Q
t "FAULT a removal waits with the lock"; grep -q "Safe Mode waits for a folder read" /tmp/t.txt || bad=1; cp /tmp/l $L
python3 - $L <<'Q' || { echo "row: DOESN'T FIT"; bad=1; }
import sys
p=sys.argv[1]; s=open(p).read(); a="        if self.removal_identity(name).as_ref() == Some(confirmed) {\n            self.cancel_official_install(name);\n        }\n"; assert s.count(a)==1; open(p,"w").write(s.replace(a,""))
Q
t "FAULT a removal doesn't cancel first"; grep -q "^test result: FAILED" /tmp/t.txt || bad=1; cp /tmp/l $L
python3 - $L <<'Q' || { echo "row: DOESN'T FIT"; bad=1; }
import sys
p=sys.argv[1]; s=open(p).read(); a="        if self.removal_identity(name).as_ref() == Some(confirmed) {\n            self.cancel_official_install(name);\n        }\n"; assert s.count(a)==1; open(p,"w").write(s.replace(a,"        self.cancel_official_install(name);\n"))
Q
t "FAULT an outdated removal cancels too"; grep -q "^test result: FAILED" /tmp/t.txt || bad=1; cp /tmp/l $L
cargo test --locked -p ardia-app --lib -- plugins:: > /tmp/p.txt 2>&1 || bad=1; echo "row: all plugin tests: $(grep '^test result' /tmp/p.txt | cut -c1-70)"; bash probe-held/lint.sh
t "as it is"; grep -q "^test result: ok" /tmp/t.txt || bad=1; exit $bad
