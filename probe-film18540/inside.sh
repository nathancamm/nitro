set -uo pipefail
pacman -Syu --noconfirm --needed xorg-server-xvfb xorg-xauth xorg-xrandr xorg-xwininfo ffmpeg nodejs python procps-ng ttf-liberation gtk3 nss alsa-lib mesa vulkan-swrast libxss libxtst libxkbcommon-x11 libcups libnotify at-spi2-core which > /tmp/p.txt 2>&1 || { echo "row: pacman failed"; tail -5 /tmp/p.txt | sed 's/^/row:   /'; }
echo "row: $(pacman -Q xorg-server-xvfb)"
useradd -m film; cp -a /w/repo /home/film/repo; mkdir -p /home/film/main; cp -a /w/repo /home/film/main/repo; cp /w/repo/probe-film18540/main-linux.mjs /home/film/main/repo/scripts/agent/film-flow-linux.mjs; chown -R film /home/film /out
root=$(ls -d /w/pkg/*/ | head -1); [ -x "$root/bin/ardia" ] || root=/w/pkg
for a in "-screen 0 1440x960x24" "-screen 0 1440x960x24 -crtcs 1@1440x960" "-screen 0 1280x1024x24" "-screen 0 640x480x24"; do echo "row: Xvfb $a: $(xvfb-run -a -s "$a -nolisten tcp" xrandr --listactivemonitors 2>&1 | tail -1 | xargs)"; done
su film -c "bash /home/film/repo/probe-film18540/films.sh '${root%/}'"
