#!/usr/bin/env bash
set -euo pipefail
A=$(dirname "$(find "$AGENT_DOWNLOADS" -name artifact.tgz | head -1)"); W=$(mktemp -d); tar -xzf "$A/artifact.tgz" -C "$W"; O=$PWD/target/film; mkdir -p "$O"
W=$(dirname "$(dirname "$(find "$W" -path '*gnome-before/resize.mp4' | head -1)")")
(sudo apt-get update -qq && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends ffmpeg fonts-dejavu-core) > /dev/null 2>&1
F=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
one() { local d=$1 name=$2 a b
  start() { python3 -c "import json,sys; r=json.load(open(sys.argv[1])); m=max(x[3] for x in r); print(next(x[0] for i,x in enumerate(r) if i>60 and x[3]<m-5)-20)" "$W/$1/frames.json"; }
  a=$(start "$d-before"); b=$(start "$d-after"); echo "row: $d starts $a $b"
  side() { echo "[$1:v]trim=start_frame=$2:end_frame=$(($2+400)),setpts=PTS-STARTPTS,scale=960:600,pad=960:660:0:60:color=$4,drawtext=fontfile=$F:text='$3':fontcolor=white:fontsize=30:x=24:y=14,split[$5r][$5s]"; }
  ffmpeg -v error -y -i "$W/$d-before/resize.mp4" -i "$W/$d-after/resize.mp4" -filter_complex "$(side 0 "$a" "Before ($name)" 0xB3261E a);$(side 1 "$b" "After ($name)" 0x1B7F37 b);[ar][br]hstack[n];[as]trim=end_frame=95,setpts=4*(PTS-STARTPTS)[as2];[bs]trim=end_frame=95,setpts=4*(PTS-STARTPTS)[bs2];[as2][bs2]hstack,drawtext=fontfile=$F:text='4x slower':fontcolor=white:fontsize=30:x=1720:y=14[s];[n][s]concat=n=2:v=1,fps=30" -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart "$O/$d.mp4"
  ffmpeg -v error -y -i "$O/$d.mp4" -vf "select='between(n,20,62)*not(mod(n,6))',scale=960:-2,tile=2x4" -frames:v 1 "$O/$d-sheet.png"; }
one gnome GNOME & g=$!; one sway Sway & s=$!; wait $g; wait $s; ls -la "$O" | sed 's/^/row: /'
