set -uo pipefail; bad=0; P=crates/ardia-ui/src
t() { git diff --quiet -- crates && { echo "cases $1 changed nothing"; bad=1; return; }; cargo test --locked -p ardia-ui --lib -- tests::text_replacements > out.txt 2>&1; echo "cases $1: $(grep '^test result' out.txt || grep -m3 '^error' out.txt)"; grep -E "^test .*FAILED|  left:| right:|assertion" out.txt | cut -c1-140 | sed 's/^/cases   /'; grep -q '^test result: FAILED' out.txt || bad=1; git checkout -q -- crates; }
cargo test --locked -p ardia-ui --lib -- tests::text_replacements > out.txt 2>&1; echo "cases as it is: $(grep '^test result' out.txt || grep -m3 '^error' -A6 out.txt)"; grep -E "panicked|  left:| right:|assertion" out.txt | cut -c1-160 | sed 's/^/cases   /'
sed -i 's/pending.spaces.retain(|space| \*space < unchanged);/pending.spaces.truncate(1); let _ = unchanged;/' $P/omnibox/word_replacement.rs; t "only the first space"
sed -i 's/pending.spaces.retain(|space| \*space < unchanged);/let _ = unchanged;/' $P/omnibox/word_replacement.rs; t "deleted spaces kept"
sed -i 's/self.replace_words_at(&spaces, self.scope_from.len(), cx);//' $P/omnibox/mod.rs; t "not inside a site search"
exit $bad
