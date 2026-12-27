set -uo pipefail
python3 lab/instrument.py || exit 9
cargo test --locked -p gpui_platform --test attached_macos --no-run > b.txt 2>&1; echo "cases build $?"; grep -E "^error" -A6 b.txt | head -20
bin=$(grep -oE "target/[^ )]*attached_macos-[0-9a-f]+" b.txt | tail -1); [ -x "$bin" ] || exit 8; echo "cases cpus $(sysctl -n hw.ncpu) $(sw_vers -productVersion)"
only=a_frame_without_the_fade; out=$(mktemp -d)
round() { name=$1 jobs=$2 burn=$3 each=$4; export MODE=$5; pids=(); for i in $(seq 1 "$burn"); do yes > /dev/null & pids+=($!); done
  w=(); for j in $(seq 1 "$jobs"); do ( for i in $(seq 1 "$each"); do "$bin" "--only=$only" > "$out/$name.$j.$i" 2>&1 || echo "exit $?" >> "$out/$name.$j.$i"; done ) & w+=($!); done; wait "${w[@]}"; for p in "${pids[@]:-}"; do [ -n "$p" ] && kill "$p"; done 2>/dev/null
  echo "cases $name ($MODE): $((jobs*each)) runs, $(cat "$out/$name".* | grep -c '^exit') failed otherwise"; cat "$out/$name".* | grep -E '^(first|newest) ' | sort | uniq -c | sort -k2,2 -k1,1rn | sed 's/^/cases   /'; cat "$out/$name".* | grep -A1 "panicked" | grep -v "^--\|panicked" | sort | uniq -c | head -5 | sed 's/^/cases   panic /'; }
for r in 1 2; do for m in raw event drawable drawable-event; do round "crowded$r-$m" 16 36 6 $m; done; done
