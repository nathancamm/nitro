set -euo pipefail
here=$PWD; mkdir -p "$here/target/a temp folder"; export TMPDIR="$here/target/a temp folder"
if command -v cygpath > /dev/null; then TMPDIR=$(cygpath -w "$TMPDIR"); fi; export TMP=$TMPDIR TEMP=$TMPDIR
cp crates/ardia-fs/src/lib.rs lib.kept; printf '\n#[cfg(test)]\nmod repeat_try {\n    #[test]\n    fn the_change_is_in() {\n        assert_eq!(super::REPEAT_TRY, 2, "still the old value");\n    }\n}\n' > try.rs
{ cat lib.kept; echo; echo 'pub const REPEAT_TRY: u32 = 2;'; cat try.rs; } > crates/ardia-fs/src/lib.rs; cp crates/ardia-fs/src/lib.rs new.rs
sed 's/REPEAT_TRY: u32 = 2/REPEAT_TRY: u32 = 1/' new.rs > crates/ardia-fs/src/lib.rs; git add crates/ardia-fs/src/lib.rs; cp new.rs crates/ardia-fs/src/lib.rs
mkdir -p .agent-revert.Lab12345; git diff -R --binary --full-index -- crates/ardia-fs/src/lib.rs > .agent-revert.Lab12345/patch; git add crates/ardia-fs/src/lib.rs
cp scripts/agent/repeat-check.mjs .agent-revert.Lab12345/check.mjs; git add -f .agent-revert.Lab12345
node .agent-revert.Lab12345/check.mjs .agent-revert.Lab12345 12 4 2 cargo test --locked -p ardia-fs --lib repeat_try
