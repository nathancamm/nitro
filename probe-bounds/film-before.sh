#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
K=$(mktemp -d); cp -R probe-bounds "$K/"
git fetch -q --depth 1 origin "$1" && git checkout -q -f --detach "$1" || { echo "row: no main"; exit 1; }
rm -rf probe-bounds; cp -R "$K/probe-bounds" .
VISIBLE=1 FILM=1 EXT=ext-film OUT=target/film-before bash probe-bounds/run.sh
