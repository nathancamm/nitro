#!/usr/bin/env bash
. probe-reauth/setup.sh
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends at-spi2-core python3-gi gir1.2-atspi-2.0 > "$W/apt2.txt" 2>&1 || echo "row: apt2 failed"
cp probe-reauth/before.mjs scripts/linux/reauth-before.mjs; cp probe-reauth/edit-before.mjs scripts/password-edit-before.mjs
sed 's/querySelector("\[name=password\]").matches(":autofill")/querySelector("[name=password]")?.matches(":autofill") ?? false/' scripts/password-edit-check.mjs > scripts/password-edit-waits.mjs; cmp -s scripts/password-edit-check.mjs scripts/password-edit-waits.mjs && echo 'row: sed changed nothing'
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends libgtk-4-1 > "$W/apt3.txt" 2>&1 || echo 'row: gtk4 failed'
python3 - <<'Q'
s=open('scripts/linux/reauth-check.mjs').read(); a="          type(wrong);\n"; assert s.count(a)==1; open('scripts/linux/reauth-empty.mjs','w').write(s.replace(a,""))
Q
pw=$(openssl rand -hex 16); echo "::add-mask::$pw"; printf '%s:%s\n' "$(id -un)" "$pw" | sudo chpasswd || echo "row: no login password"
font default default; font liberation "Liberation Sans"; font noto "Noto Sans"; font dejavu "DejaVu Sans"; font urw "URW Bookman"; font tall "Noto Nastaliq Urdu"
login() { local name=$1 script=$2; mkdir -p "$O/$name"; ARDIA_LOGIN_PASSWORD=$pw FONTCONFIG_FILE="$W/${name%%+*}.conf" timeout -k 20 280 node "$script" --app "$APP" --out "$O/$name" --no-sandbox > "$O/$name/out.txt" 2>&1; echo "row: $name exit $?"; grep -hE "^(PASS|FAIL|GAP|SKIP)" "$O/$name/out.txt" | grep -vE "launch [12]|turned Sync on" | cut -c1-260 | sort -u | sed 's/^/row:    /'; }
edit() { local name=$1 script=$2; mkdir -p "$O/$name"; ARDIA_LOGIN_PASSWORD=$pw FONTCONFIG_FILE="$W/${name%%+*}.conf" timeout -k 20 280 node "$script" "$APP" --out "$O/$name" > "$O/$name/out.txt" 2>&1; echo "row: $name exit $?"; tail -6 "$O/$name/out.txt" | cut -c1-240 | sed 's/^/row:    /'; }
go() { local out="$W/$2.rows"; "$@" > "$out" 2>&1 & sleep 5; }
cp "$W/noto.conf" "$W/gnome.conf"
go edit liberation+edit-before scripts/password-edit-before.mjs; go edit liberation+edit-after scripts/password-edit-check.mjs; go edit liberation+edit-waits scripts/password-edit-waits.mjs; go edit noto+edit-waits scripts/password-edit-waits.mjs; wait
export XDG_CURRENT_DESKTOP=GNOME XDG_SESSION_DESKTOP=gnome; go check gnome+before scripts/linux/reauth-before.mjs; go check gnome+after scripts/linux/reauth-check.mjs; unset XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP; go check noto+gtk4 scripts/linux/reauth-check.mjs; wait
for n in liberation+edit-before liberation+edit-after liberation+edit-waits noto+edit-waits gnome+before gnome+after noto+gtk4; do cat "$W/$n.rows"; done; find "$O" -name '*.log' -delete; exit 0
