#!/usr/bin/env bash
. probe-reauth/setup.sh
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends at-spi2-core python3-gi gir1.2-atspi-2.0 > "$W/apt2.txt" 2>&1 || echo "row: apt2 failed"
cp probe-reauth/before.mjs scripts/linux/reauth-before.mjs
python3 - <<'Q'
s=open('scripts/linux/reauth-check.mjs').read(); a="          type(wrong);\n"; assert s.count(a)==1; open('scripts/linux/reauth-empty.mjs','w').write(s.replace(a,""))
Q
pw=$(openssl rand -hex 16); echo "::add-mask::$pw"; printf '%s:%s\n' "$(id -un)" "$pw" | sudo chpasswd || echo "row: no login password"
font default default; font liberation "Liberation Sans"; font noto "Noto Sans"; font dejavu "DejaVu Sans"; font urw "URW Bookman"; font tall "Noto Nastaliq Urdu"
login() { local name=$1 script=$2; mkdir -p "$O/$name"; ARDIA_LOGIN_PASSWORD=$pw FONTCONFIG_FILE="$W/${name%%+*}.conf" timeout -k 20 280 node "$script" --app "$APP" --out "$O/$name" --no-sandbox > "$O/$name/out.txt" 2>&1; echo "row: $name exit $?"; grep -hE "^(PASS|FAIL|GAP|SKIP)" "$O/$name/out.txt" | grep -vE "launch [12]|turned Sync on" | cut -c1-260 | sort -u | sed 's/^/row:    /'; }
edit() { local name=$1; mkdir -p "$O/$name"; ARDIA_LOGIN_PASSWORD=$pw FONTCONFIG_FILE="$W/${name%%+*}.conf" timeout -k 20 280 node scripts/password-edit-check.mjs "$APP" --out "$O/$name" > "$O/$name/out.txt" 2>&1; echo "row: $name exit $?"; tail -6 "$O/$name/out.txt" | cut -c1-240 | sed 's/^/row:    /'; }
go() { local out="$W/$2.rows"; "$@" > "$out" 2>&1 & sleep 5; }
go login liberation+after scripts/linux/reauth-check.mjs; go login noto+after scripts/linux/reauth-check.mjs; go login tall+after scripts/linux/reauth-check.mjs; go check noto+before scripts/linux/reauth-before.mjs; wait
go login dejavu+after scripts/linux/reauth-check.mjs; go login urw+after scripts/linux/reauth-check.mjs; go check tall+before scripts/linux/reauth-before.mjs; go check noto+empty scripts/linux/reauth-empty.mjs; wait
go check liberation+before scripts/linux/reauth-before.mjs; go check liberation+empty scripts/linux/reauth-empty.mjs; go edit liberation+edit; go edit noto+edit; wait
for n in liberation+before liberation+after liberation+empty noto+before noto+after noto+empty tall+before tall+after dejavu+after urw+after liberation+edit noto+edit; do cat "$W/$n.rows" 2>/dev/null || echo "row: $n has no result"; done
find "$O" -name '*.png' ! -name '*asked*' ! -name '*wrong-password-typed*' ! -name '*login-password*' -delete; find "$O" -name '*.log' -delete; exit 0
