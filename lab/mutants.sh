set -uo pipefail; bad=0; P=engine/patches/chromium-desktop-app-move-no-new-tab.patch; S=engine/ardiacore/src/ardia/core/ac_seams.mm; T=engine/ardiacore-linux/tests/test_app_move_no_new_tab.py
python3 -m unittest $T > out.txt 2>&1; echo "cases as it is: $(tail -1 out.txt)"; grep -q '^OK' out.txt || bad=1
t() { git diff --quiet -- engine && { echo "cases $1 changed nothing"; bad=1; return; }; python3 -m unittest $T > out.txt 2>&1; echo "cases $1: $(tail -1 out.txt)"; grep -E "^(FAIL|ERROR|AssertionError)" out.txt | sort -u | head -4 | cut -c1-150 | sed 's/^/cases   /'; grep -q '^FAILED' out.txt || bad=1; git checkout -q -- engine; }
sed -i 's/^+      g_ardia_outlives_its_tabs \&\& g_ardia_outlives_its_tabs(browser);/+      false;/' $P; t "the Mac never says its window stays"
sed -i 's/g_ardia_outlives_its_tabs \&\& g_ardia_outlives_its_tabs(browser)/g_ardia_outlives_its_tabs/' $P; t "the Mac says it for every window"
sed -i '/g_ardia_outlives_its_tabs = &OutlivesItsTabs;/d' $S; t "hook not installed"
sed -i 's/return host \&\& !host->closing();/return host;/' $S; t "closing windows too"
sed -i 's/^chromium chromium-desktop-app-move-no-new-tab.patch$/& linux,win/' engine/patches/series; t "patch not on the Mac"
exit $bad
