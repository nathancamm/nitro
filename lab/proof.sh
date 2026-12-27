set -uo pipefail
T=third_party/gpui/gpui_platform/tests; out=$(mktemp -d)
build() { cargo test --locked -p gpui_platform --test attached_macos --no-run > b.txt 2>&1; echo "cases build $1 $?"; grep -E "^(error|warning: unused)" -A6 b.txt | head -20 | sed 's/^/cases  /'; cp "$(grep -oE "target/[^ )]*attached_macos-[0-9a-f]+" b.txt | tail -1)" "$out/$1" || exit 8; }
build after; cp $T/attached_macos.rs n1; cp $T/macos/layout_cycle.rs n2; cp lab/old-attached.txt $T/attached_macos.rs; cp lab/old-layout.txt $T/macos/layout_cycle.rs; touch $T/attached_macos.rs; build before; cp n1 $T/attached_macos.rs; cp n2 $T/macos/layout_cycle.rs
echo "cases macOS $(sw_vers -productVersion), $(sysctl -n hw.ncpu) CPUs, 16 copies at once beside 36 busy loops"
pids=(); for i in $(seq 1 36); do yes > /dev/null & pids+=($!); done
crowd() { side=$1 n=$2 jobs=$3 each=$4 tag=$5; w=(); for j in $(seq 1 "$jobs"); do ( for i in $(seq 1 "$each"); do "$out/$side" "--only=$n" > "$out/$side.$n.$tag.$j.$i" 2>&1 || echo "exit $?" >> "$out/$side.$n.$tag.$j.$i"; done ) & w+=($!); done; wait "${w[@]}"; }
tell() { side=$1 n=$2; echo "cases $side $n: $(cat "$out/$side.$n".* | grep -c '^exit') of $(ls "$out/$side.$n".* | wc -l | tr -d ' ') failed"; cat "$out/$side.$n".* | grep -A1 panicked | grep -v "^--\|panicked" | cut -c1-150 | sort | uniq -c | sort -rn | head -3 | sed 's/^/cases    /'; }
for n in classic_window_glass_pins_its_window_side_until_the_next_frame a_frame_moves_the_traffic_lights_as_it_presents; do for r in 1 2 3; do crowd before $n 16 4 $r; crowd after $n 16 4 $r; done; tell before $n; tell after $n; done
F=a_frame_without_the_fade_hides_its_layer_while_a_later_fade_waits; crowd after $F 16 6 1; tell after $F
for p in "${pids[@]}"; do kill "$p"; done 2>/dev/null; wait 2>/dev/null
! ls "$out"/after.* | xargs grep -l "^exit"
