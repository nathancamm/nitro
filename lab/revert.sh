set -uo pipefail; bad=0; P=crates/ardia-ui/src
t() { git diff --quiet -- crates && { echo "cases $1 changed nothing"; bad=1; return; }; cargo test --locked -p ardia-ui --lib -- tests::text_replacements > out.txt 2>&1; echo "cases $1: $(grep '^test result' out.txt || grep -m3 '^error' out.txt)"; grep -E "^test .*FAILED|  left:| right:" out.txt | cut -c1-140 | sed 's/^/cases   /'; grep -q '^test result: FAILED' out.txt || bad=1; git checkout -q -- crates; }
sed -i '/self.history.undo_to_selection(caret.clone());/d' $P/primitives/text_input/replacements.rs; t "undo caret"
sed -i 's/self.space_just_typed(&before, &next, edit, cx),/keyword_by_space(\&before, \&next).map(|k| k.from.len() - 1).or_else(|| self.space_just_typed(\&before, \&next, edit, cx)),/' $P/omnibox/mod.rs; t "undo counts as typing"
sed -i 's/TextInput::exact(crate::content/TextInput::new(crate::content/' $P/window/browser_window.rs; t "find not exact"
sed -i 's/Some((Some(keyword), pending.space))/Some((Some(keyword), None))/' $P/omnibox/word_replacement.rs; t "waiting space forgotten"
exit $bad
