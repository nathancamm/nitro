#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
(sudo apt-get update -qq; sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends xvfb ffmpeg x11-xserver-utils fonts-liberation libgtk-3-0 libnss3 libasound2t64 libgbm1 libegl1 mesa-vulkan-drivers libgl1-mesa-dri) > /tmp/a.txt 2>&1 || echo "row: apt failed"
echo "row: Ubuntu $(dpkg -s xvfb | grep ^Version), asks with: $(node -e 'import("./scripts/agent/film-flow-linux.mjs").then((m)=>{const {spawnSync}=require("child_process");const h=spawnSync("Xvfb",["-help"],{encoding:"utf8"});console.log(m.screenArgs(h.stdout+"\n"+h.stderr).join(" "))})')"
python3 -m unittest discover -s scripts/linux -p 'test_x11_windows.py' 2>&1 | tail -1 | sed 's/^/row: reader tests: /'
P=$(find "$AGENT_DOWNLOADS" -name 'Ardia-*-linux-x64.tar.xz' ! -name '*symbols*' | head -1); mkdir -p target/film18540/ubuntu
for s in "settings-page --page general --scroll 640" close-second-window; do n=${s%% *}; timeout 240 node scripts/agent/film-flow --scenario $s --mode light --before "$P" --after "$P" --out "$PWD/target/film18540/ubuntu/$n.mp4" --json > "/tmp/$n.txt" 2>&1; echo "row: ubuntu $n exit $?"; grep -E "film-flow:|rror" "/tmp/$n.txt" | head -3 | cut -c1-300 | sed 's/^/row:   /'; done
sed -i '/^watch > /d;/^film main-/d;/^kill \$w/d' probe-film18540/films.sh
bash probe-film18540/run.sh
