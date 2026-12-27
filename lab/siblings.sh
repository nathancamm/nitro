set -uo pipefail
cargo test --locked -p gpui_platform --test attached_macos --no-run > b.txt 2>&1; echo "cases build $?"
bin=$(grep -oE "target/[^ )]*attached_macos-[0-9a-f]+" b.txt | tail -1); [ -x "$bin" ] || exit 8
out=$(mktemp -d); pids=(); for i in $(seq 1 36); do yes > /dev/null & pids+=($!); done
python3 - > names.txt <<'P'
import re
t=open('third_party/gpui/gpui_platform/tests/attached_macos.rs').read()
for m in re.finditer(r'(?ms)^        ([a-z_0-9]+)(?: =[^,]*?(?:\([^)]*\))?)?,$',t[t.index('const OWN_THREAD_CHECKS'):t.index('const LATER_CHECKS')+t[t.index('const LATER_CHECKS'):].index('];')]):
    n=m.group(1); b=re.search(r'(?ms)^    fn '+n+r'\(.*?^    }$',t)
    if b and re.search(r'\.draw\(',b.group(0)): print(n)
P
echo "cases checks $(wc -l < names.txt)"
one() { n=$1; f=0; for r in 1 2 3; do w=(); for j in $(seq 1 8); do ( timeout 100 "$bin" "--only=$n" > "$out/$n.$r.$j" 2>&1 || echo "exit $?" >> "$out/$n.$r.$j" ) & w+=($!); done; wait "${w[@]}"; done; echo "cases $n: $(cat "$out/$n".* | grep -c '^exit') of 24 failed"; cat "$out/$n".* | grep -A1 "panicked" | grep -v "^--\|panicked" | cut -c1-160 | sort | uniq -c | sort -rn | head -3 | sed 's/^/cases    /'; }
command -v timeout > /dev/null || timeout() { shift; "$@"; }
export bin out; mapfile -t names < names.txt 2>/dev/null || { names=(); while read -r n; do names+=("$n"); done < names.txt; }
i=0; for n in "${names[@]}"; do one "$n" & i=$((i+1)); [ $((i%2)) = 0 ] && wait $(jobs -p | tail -2) ; done; wait $(jobs -p | tail -2); for p in "${pids[@]}"; do kill "$p"; done 2>/dev/null; true
