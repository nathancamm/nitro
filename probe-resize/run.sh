#!/usr/bin/env bash
set -uo pipefail
all=$PWD/target/resize; mkdir -p "$all"; T=$(mktemp -d); D=${AGENT_DOWNLOADS:-/nowhere}; root=$PWD
read -ra desktops <<< "${DESKTOPS:-gnome sway x11}"; read -ra sides <<< "${SIDES:?name:commit:run:engine ...}"
(sudo apt-get update -qq; sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends mutter pipewire wireplumber gstreamer1.0-pipewire gstreamer1.0-tools gstreamer1.0-plugins-good gstreamer1.0-plugins-base gstreamer1.0-plugins-ugly python3-dbus python3-gi python3-numpy ffmpeg dbus-x11 mesa-vulkan-drivers libgl1-mesa-dri libegl1 libnss3 libgbm1 libasound2t64 libgtk-3-0t64 sway swaybg wf-recorder xvfb openbox xdotool x11-xserver-utils zstd) > "$T/apt.txt" 2>&1 & apt=$!
wait $apt || { tail -15 "$T/apt.txt"; exit 1; }
sudo rm -f /usr/share/dbus-1/services/org.freedesktop.secrets.service /usr/share/dbus-1/services/org.gnome.keyring.service /usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service
[ ! -e /proc/sys/kernel/apparmor_restrict_unprivileged_userns ] || sudo sysctl -qw kernel.apparmor_restrict_unprivileged_userns=0
for side in "${sides[@]}"; do
  IFS=: read -r name sha run engine <<< "$side"; bins=$T/bins-$name; app=$T/app-$name; mkdir -p "$bins" "$app"
  git fetch -q --depth 1 origin "$sha" && git worktree add -q --detach "$T/src-$name" "$sha" || { echo "row: no source for $name"; exit 1; }
  tar -I 'zstd -d -T0' -xf "$D/$run/linux-ci-bins-x64/linux-bins.tar.zst" -C "$bins" || exit 1
  chmod 755 "$bins/ardia-update-verify"
  e=$T/engine-${engine/@/}
  if [ ! -d "$e" ]; then mkdir "$e"
    if [[ $engine == @* ]]; then k=${engine#@}; n=ArdiaCore-$k-linux-x64.tar.xz; d=$T/dl-$k; mkdir "$d"
      for f in "$n" "$n.sha256"; do curl -fsSL --retry 3 -o "$d/$f" "https://github.com/ardia-browser/ardia/releases/download/engine-$k/$f" || { echo "row: no engine $k"; exit 1; }; done
    else d=$D/$engine/engine-dev-linux-x64; ls "$d"; fi
    (cd "$d" && for x in *.tar.xz.sha256; do [ ! -f "${x%.sha256}" ] || sha256sum -c --quiet "$x" || exit 1; done) || { echo "row: a bad checksum"; exit 1; }
    z=$(find "$d" -name '*.tar.xz' ! -name '*-symbols*' ! -name '*-source*' | head -1); tar -xf "$z" -C "$e" || exit 1
  fi
  e=$(dirname "$(find "$e" -name chrome -type f | head -1)")
  (cd "$T/src-$name" && python3 scripts/linux/package.py --cpu x64 --out "$e" --app-lib "$bins/libardia_app_host.so" --version 0.2.99 --update-verify "$bins/ardia-update-verify" --destination "$app/app.tar.xz" --fast --allow-host-glibc) > "$T/package-$name.txt" 2>&1 || { tail -20 "$T/package-$name.txt"; exit 1; }
  tar -xf "$app/app.tar.xz" -C "$app"; b=$(find "$app" -path '*/bin/ardia' | head -1); printf -v "bin_$name" %s "$b"
  echo "row: $name: app $(sha256sum "$bins/libardia_app_host.so" | cut -c1-12), engine $(sha256sum "$e/chrome" | cut -c1-12)"
done
film() {
  local out=$1; mkdir -p "$out"; export XDG_RUNTIME_DIR; XDG_RUNTIME_DIR=$(mktemp -d "$T/run.XXXX"); chmod 700 "$XDG_RUNTIME_DIR"; export LIBGL_ALWAYS_SOFTWARE=1; unset DISPLAY WAYLAND_DISPLAY SWAYSOCK
  case $DESKTOP in
    gnome) export WAYLAND_DISPLAY=ardia-test XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=GNOME
      timeout 300 dbus-run-session -- bash -c 'pipewire > "$1/pipewire.txt" 2>&1 & sleep 1; wireplumber > "$1/wireplumber.txt" 2>&1 & sleep 1
        WAYLAND_DISPLAY= mutter --headless --wayland --no-x11 --virtual-monitor 1600x1000 --wayland-display ardia-test > "$1/desktop.txt" 2>&1 & m=$!
        for i in $(seq 60); do [ -S "$XDG_RUNTIME_DIR/ardia-test" ] && break; sleep 0.25; done
        /usr/bin/python3 "$2/probe-resize/drag.py" "$1"; r=$?; kill $m; exit $r' _ "$out" "$root";;
    sway) export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=sway
      printf '%s\n' 'output HEADLESS-1 mode 1600x1000@60Hz' 'output HEADLESS-1 bg #204080 solid_color' 'default_floating_border pixel 10' 'client.focused #204080 #204080 #ffffff #204080 #204080' 'client.focused_inactive #204080 #204080 #ffffff #204080 #204080' 'client.unfocused #204080 #204080 #ffffff #204080 #204080' 'for_window [app_id=".*"] floating enable, border pixel 10, resize set 1300 820, move position 80 60' 'xwayland disable' > "$T/sway.conf"
      timeout 300 dbus-run-session -- bash -c 'WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman sway -c "$3/sway.conf" > "$1/desktop.txt" 2>&1 & m=$!
        for i in $(seq 60); do s=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.*.sock 2>/dev/null | head -1); [ -n "$s" ] && break; sleep 0.25; done
        export SWAYSOCK=$s WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -E "^wayland-[0-9]+$" | head -1); swaymsg --version
        /usr/bin/python3 "$2/probe-resize/drag.py" "$1"; r=$?; swaymsg -t get_tree | grep -E "app_id|floating|border\"" | sort | uniq -c | head; kill $m; exit $r' _ "$out" "$root" "$T";;
    x11) export DISPLAY=:77 XDG_SESSION_TYPE=x11 XDG_CURRENT_DESKTOP=XFCE
      timeout 300 dbus-run-session -- bash -c 'Xvfb :77 -screen 0 1600x1000x24 -nolisten tcp > "$1/desktop.txt" 2>&1 & m=$!; sleep 2; xsetroot -solid "#204080"; openbox >> "$1/desktop.txt" 2>&1 & sleep 1
        /usr/bin/python3 "$2/probe-resize/drag.py" "$1"; r=$?; kill $m; exit $r' _ "$out" "$root";;
  esac
}
bad=0
for desktop in "${desktops[@]}"; do for side in "${sides[@]}"; do name=${side%%:*}; v=bin_$name; [ "$name" != control ] || [ "$desktop" = gnome ] || continue; out=$all/$desktop-$name
  echo "row: == $desktop, $name"; (export DESKTOP=$desktop ARDIA_BIN=${!v}; film "$out") 2>&1 | grep -aE "^row|Error|error|sway|app_id|Traceback|line|never|stopped|ended" | cut -c1-260; r=${PIPESTATUS[0]}; [ "$r" = 0 ] || { bad=1; echo "row: exit $r"; tail -4 "$out/ardia.txt" "$out/desktop.txt" 2>/dev/null | cut -c1-240; }
  [ ! -f "$out/raw.mkv" ] || { ffmpeg -v error -y -i "$out/raw.mkv" -c:v libx264 -crf 20 -pix_fmt yuv420p "$out/resize.mp4" < /dev/null && rm -f "$out/raw.mkv"; }; rm -f "$out"/at-*[1-9]0.png
done; done
exit $bad
