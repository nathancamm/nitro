set -uo pipefail
(sudo apt-get update -q && sudo apt-get install -yq ffmpeg fonts-dejavu-core) >/dev/null 2>&1; mkdir -p got target/move-joined
tar -xzf "$(find "$AGENT_DOWNLOADS" -name artifact.tgz | head -1)" -C got; d=$(dirname "$(find got -name before-dialog.json | head -1)"); node lab/join.mjs "$d" target/move-joined
