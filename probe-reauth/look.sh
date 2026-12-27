#!/usr/bin/env bash
. probe-reauth/setup.sh
font default default; font liberation "Liberation Sans"; font noto "Noto Sans"; font dejavu "DejaVu Sans"; font urw "URW Bookman"
for f in default liberation noto dejavu urw; do check $f scripts/linux/reauth-check.mjs > "$W/$f.rows" 2>&1 & sleep 6; done; wait
cat "$W"/*.rows; find "$O" -name '*.png' ! -name '*wrong-password-asked*' ! -name '*wrong-password-typed*' ! -name '*wrong-password-checked*' ! -name '*cancel-asked*' -delete; ls "$O/noto" | tr '\n' ' ' | sed 's/^/row: /'; exit 0
