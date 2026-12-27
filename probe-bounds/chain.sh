#!/usr/bin/env bash
cd /Users/barreloflube/.t3/worktrees/ardia/t3-7a389609-933f6a4cc6bb6f6c
fresh() { git fetch -q origin main; git diff --quiet HEAD origin/main -- scripts/agent/run || git rebase -q origin/main || { echo "== rebase needs a person"; exit 1; }; }
fresh; bash probe-held/one.sh own --runner ubuntu --timeout 2700 -- bash probe-bounds/own.sh; grep -aq "tests exit 0" target/held-logs/own-full.log || { echo "== stopped: tests failed"; exit 1; }
fresh; bash probe-held/one.sh film-build --runner macos --timeout 3300 --artifact target/film-apps --no-download --download 52078453979/engine-dev-mac-arm64 -- bash probe-bounds/build-both.sh 52078453979 "$(git rev-parse 37ba5edc60c)"
A=$(grep -aoE "[0-9]{8,}/[A-Za-z0-9._-]+" target/held-logs/film-build.log | grep -v 52078453979 | tail -1); echo "== artifact $A"; [ -n "$A" ] || exit 1
fresh; bash probe-held/one.sh film-both --runner macos-26 --timeout 1500 --artifact target/film-both --download "$A" -- bash probe-bounds/film-both.sh
