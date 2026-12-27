set -uo pipefail
A=$1; export HOME=/home/film
watch() { for i in $(seq 200); do for s in /tmp/.X11-unix/X*; do [ -S "$s" ] || continue; python3 -I /home/film/repo/scripts/linux/x11_windows.py --display ":${s##*X}" 2>/dev/null; done; sleep 0.5; done | grep -v '^\[\]$' | sed -E 's/"id": "[^"]*", //g' | sort | uniq -c | sort -rn | head -14; }
film() { local n=$1 dir=$2; shift 2; mkdir -p "/out/$n"; (cd "$dir" && timeout 240 node scripts/agent/film-flow "$@" --mode light --before "$A" --after "$A" --out "/out/$n/film.mp4" --json) > "/out/$n/out.txt" 2>&1; echo "row: == $n exit $?"; grep -aE "rror|would hide|covers|crash" "/out/$n/out.txt" | head -5 | cut -c1-420 | sed 's/^/row:   /'; }
watch > /tmp/seen-main.txt & w=$!
film main-general /home/film/main/repo --scenario settings-page --page general --scroll 640
film main-two /home/film/main/repo --scenario close-second-window
kill $w; wait 2>/dev/null; echo "row: windows seen under main:"; sed 's/^/row:   /' /tmp/seen-main.txt | cut -c1-500
film fix-general /home/film/repo --scenario settings-page --page general --scroll 640
film fix-two /home/film/repo --scenario close-second-window
sed -i 's/takesMonitorSize(help) ?/takesMonitorSize(help) \&\& false ?/' /home/film/repo/scripts/agent/film-flow-linux.mjs
film guard-general /home/film/repo --scenario settings-page --page general --scroll 640
film guard-two /home/film/repo --scenario close-second-window
find /out -type f | sed 's/^/row: /'
