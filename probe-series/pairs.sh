#!/usr/bin/env bash
set -uo pipefail
C=~/.cache/ardia; M=scripts/engine/main-checker.py; N=scripts/engine/series-zero-fuzz.py; cp probe-series/main-checker.txt $M; K=$(mktemp -d)
python3 probe-series/measure.py "fill" $N > /dev/null; ls "$C/series-base" | grep -c "json$" | sed 's/^/row: listings kept: /'
main() { mkdir "$K/$1"; mv "$C/helium" "$K/$1/"; mv "$C"/series-base/*.json "$K/$1/"; "${@:2}"; [ ! -d "$C/helium" ] || mv "$C/helium" "$K/$1/refetched"; mv "$K/$1/helium" "$C/"; mv "$K/$1"/*.json "$C/series-base/"; }
for i in 1 2 3 4; do
  if ((i % 2)); then main $i python3 probe-series/measure.py "main, $i" $M; python3 probe-series/measure.py "this PR, $i" $N
  else python3 probe-series/measure.py "this PR, $i" $N; main $i python3 probe-series/measure.py "main, $i" $M; fi
done
export OFFLINE=1 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9
main off python3 probe-series/measure.py "main, servers down" $M; python3 probe-series/measure.py "this PR, servers down" $N; exit 0
