#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
O=$PWD/target/film18540; mkdir -p "$O" && chmod 777 "$O"; P=$(find "$AGENT_DOWNLOADS" -name 'Ardia-*-linux-x64.tar.xz' ! -name '*symbols*' | head -1); echo "row: package $(basename "$P")"
W=$(mktemp -d); chmod 755 "$W"; mkdir "$W/pkg"; tar -xJf "$P" -C "$W/pkg"; cp -a . "$W/repo"; chmod -R a+rX "$W"
docker run --rm --init --security-opt seccomp=unconfined --security-opt apparmor=unconfined --shm-size=1g -v "$W:/w" -v "$O:/out" archlinux:latest bash /w/repo/probe-film18540/inside.sh "$@"
