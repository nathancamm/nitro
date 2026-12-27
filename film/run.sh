#!/usr/bin/env bash
set -uo pipefail
before=${1:?}; export CARGO_TERM_COLOR=never; out=$PWD/target/film-ids; root=$HOME/sm/w; mkdir -p "$out" "$HOME/sm"
stop() { echo "FATAL $1"; exit 1; }
sudo apt-get update -q > /dev/null 2>&1; sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q xvfb dbus-x11 libxtst6 mesa-vulkan-drivers imagemagick x11-utils openbox xdotool ffmpeg fonts-dejavu-core mold > /tmp/apt.log 2>&1 || { tail -5 /tmp/apt.log; stop apt; }
T=crates/ardia-sync/src/adapters/pinned/old_key_tests.rs; cp $T /tmp/kept.rs; cat film/seed.rs >> $T
rm -rf "${root:?}"; mkdir -p "$root"; SEED_ROOT=$root cargo test --locked -p ardia-sync --lib -- seed_three_computers --nocapture > /tmp/seed.log 2>&1 || { grep -A12 -E '^error|panicked' /tmp/seed.log | head -60; stop seed; }
cp /tmp/kept.rs $T; grep SEED /tmp/seed.log; ls -la "$root" "$root/A"; tar -C "$root" -cf /tmp/seed.tar .
scripts/agent/film-linux-app before --before "$before" --out target/before > /tmp/b.log 2>&1 || { tail -30 /tmp/b.log; stop "the before build"; }
scripts/agent/film-linux-app after --out target/after > /tmp/a.log 2>&1 || { tail -30 /tmp/a.log; stop "the after build"; }
scripts/linux/fetch-engine.sh --nearest --deepen > /tmp/engine 2> /tmp/engine.log || { tail -10 /tmp/engine.log; stop engine; }
engine=$(tail -1 /tmp/engine); code=0; n=90
printf '#!/usr/bin/env bash\nopenbox & w=$!; sleep 2; code=0; "$@" || code=$?; kill $w; exit $code\n' > /tmp/desk.sh
for s in before after; do
  python3 scripts/linux/package.py --out "$engine" --app-lib "$PWD/target/$s/libardia_app_host.so" --stage-only "/tmp/app-$s" --no-ubo-seed --allow-host-glibc > /tmp/p.log 2>&1 || { tail -20 /tmp/p.log; stop "the package of $s"; }
  exe=$(find "/tmp/app-$s" -path '*bin/ardia' -perm -u+x | sed -n 1p); [ -x "$exe" ] || stop "no app in $s"
  for take in 1 2; do n=$((n + 1)); rm -rf "${root:?}"; mkdir -p "$root"; tar -C "$root" -xf /tmp/seed.tar; chmod 700 "$root"/[ABC]
    xvfb-run -n $n -s "-screen 0 1180x900x24" dbus-run-session -- bash /tmp/desk.sh timeout 280 node film/film.mjs $s "$exe" "$root" "$out" && break; [ $take = 1 ] || code=1; done
  tail -5 "$out/$s-A.log"
done
F=/usr/share/fonts/truetype/dejavu
top() { local at; at=$(cat "$out/$1.at"); printf "setpts=PTS-STARTPTS,pad=1160:530:0:60:color=0xf8fafc,drawtext=fontfile=$F/DejaVuSans-Bold.ttf:text='%s':fontsize=26:fontcolor=%s:x=20:y=16,drawtext=fontfile=$F/DejaVuSans.ttf:text='Computer A':fontsize=20:fontcolor=0x334155:x=235:y=24,drawtext=fontfile=$F/DejaVuSans.ttf:text='Computer C':fontsize=20:fontcolor=0x334155:x=810:y=24,drawtext=fontfile=$F/DejaVuSans.ttf:text='Computers A and B sync. Mail is pinned on both.':fontsize=20:fontcolor=0x334155:x=(w-text_w)/2:y=492:enable='lt(t,5)',drawtext=fontfile=$F/DejaVuSans.ttf:text='Computer C joins. It had changed its Mail pin to Calendar and renamed the folder.':fontsize=20:fontcolor=0x334155:x=(w-text_w)/2:y=492:enable='between(t,5,%s)',drawtext=fontfile=$F/DejaVuSans-Bold.ttf:text='%s':fontsize=20:fontcolor=%s:x=(w-text_w)/2:y=492:enable='gt(t,%s)'" "$2" "$3" "$at" "$4" "$3" "$at"; }
[ $code = 0 ] && { ffmpeg -v error -y -i "$out/before.mp4" -i "$out/after.mp4" -filter_complex "[0:v]$(top before Before 0xb91c1c 'One pin is left. It is still called Mail, but opens Calendar.')[a];[1:v]$(top after After 0x15803d 'Mail and Calendar are both there')[b];[a][b]vstack=inputs=2,format=yuv420p" -r 60 -c:v libx264 -preset slow -crf 20 -movflags +faststart "$out/before-after.mp4" || code=1; ffprobe -v error -show_entries stream=width,height,duration -of csv=p=0 "$out/before-after.mp4"; }
rm -f "$out"/before.mp4 "$out"/after.mp4; ls -la "$out"; echo "results: film=$code"; exit $code
