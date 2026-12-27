set -uo pipefail
T=third_party/gpui/gpui_platform/tests; out=$(mktemp -d)
whole() { for i in 1 2 3; do cargo test --locked -p gpui_platform --test attached_macos > "$out/$1.$i" 2>&1; echo "cases whole $1 #$i: exit $?"; grep -A3 "panicked at" "$out/$1.$i" | cut -c1-260 | sed 's/^/cases    /'; done; }
whole after
n=a_deferred_frame_sets_the_layer_opacity_as_it_presents; bin=$(ls -t target/debug/build/gpui_platform/*/out/attached_macos-* "${CARGO_TARGET_DIR:-target}"/debug/deps/attached_macos-* 2>/dev/null | grep -v '\.d$' | head -1)
pids=(); for i in $(seq 1 36); do yes > /dev/null & pids+=($!); done
for n in a_deferred_frame_sets_the_layer_opacity_as_it_presents a_page_wakes_behind_the_shown_page_while_frames_wait_for_the_gpu a_woken_page_stays_warming_over_queued_frames_that_showed_it; do w=(); for j in $(seq 1 16); do ( for i in 1 2 3 4 5 6; do "$bin" "--only=$n" > "$out/$n.$j.$i" 2>&1 || echo "exit $?" >> "$out/$n.$j.$i"; done ) & w+=($!); done; wait "${w[@]}"; echo "cases after $n: $(cat "$out/$n".* | grep -c '^exit') of 96 failed"; cat "$out/$n".* | grep -A1 panicked | grep -v "^--\|panicked" | sort | uniq -c | sed 's/^/cases    /'; done
for p in "${pids[@]}"; do kill "$p"; done 2>/dev/null; wait 2>/dev/null
cp lab/old-attached.txt $T/attached_macos.rs; cp lab/old-layout.txt $T/macos/layout_cycle.rs; touch $T/attached_macos.rs; whole before
