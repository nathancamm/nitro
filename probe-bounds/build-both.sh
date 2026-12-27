#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
E=$(mktemp -d); O=$PWD/target/film-apps; mkdir -p "$O"
tar -xJf "$(ls "$AGENT_DOWNLOADS/$1/engine-dev-mac-arm64"/*.tar.xz | grep -vE "symbols|source" | head -1)" -C "$E"
build() { local n=$1; shift; scripts/build-gpui-macos.sh "$@" --test-build --arch arm64 --out "$O/$n" > /tmp/b.txt 2>&1; local r=$?; echo "row: $n, $(git log -1 --format=%h), build exit $r"; [ $r = 0 ] || { grep -E "^error" -A8 /tmp/b.txt | head -30 | cut -c1-200 | sed 's/^/row:   /'; tail -8 /tmp/b.txt | cut -c1-200 | sed 's/^/row:   T /'; exit 1; }; }
build after --framework "$(find "$E" -maxdepth 5 -name 'Chromium Framework.framework' | head -1)"
git fetch -q --depth 1 origin "$2" && git checkout -q -f --detach "$2" || { echo "row: no main"; exit 1; }
build before; du -sh "$O"/* | sed 's/^/row: /'; find "$O" -maxdepth 2 | sed 's/^/row: /'
