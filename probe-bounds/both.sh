#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only on a CI machine"; exit 1; }
K=$(mktemp -d); cp -R probe-bounds "$K/"
echo "row: === after"; VISIBLE=1 OUT=target/shots-both/after DATA=bpa ENGINE=$1 bash probe-bounds/run.sh
git fetch -q --depth 1 origin "$2" && git checkout -q -f --detach "$2" || { echo "row: no main"; exit 1; }
rm -rf probe-bounds; cp -R "$K/probe-bounds" .
echo "row: === before, $(git log -1 --format=%h)"; VISIBLE=1 OUT=target/shots-both/before DATA=bpb ENGINE= bash probe-bounds/run.sh
