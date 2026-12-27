#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
W=$(mktemp -d); tar -xzf "$(find "$AGENT_DOWNLOADS" -name artifact.tgz | head -1)" -C "$W"
for n in before after; do echo "row: === $n"; READY=$(find "$W" -path "*/$n/*.app" -maxdepth 5 -name '*.app' | head -1) VISIBLE=1 FILM=1 EXT=ext-film DATA=bp-$n OUT=target/film-both/$n bash probe-bounds/run.sh; done
