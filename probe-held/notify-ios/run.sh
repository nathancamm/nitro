#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")"; mkdir -p ../../target/shots; ls -d /Applications/Xcode*.app | tr '\n' ' ' | sed 's/^/row: /'; echo
X=$(ls -d /Applications/Xcode*.app | sort -V | tail -1); export DEVELOPER_DIR="$X/Contents/Developer"; xcodebuild -version | tr '\n' ' ' | sed 's/^/row: /'; echo
ruby -e 'require "xcodeproj"' 2>/dev/null || { gem install --user-install xcodeproj > /tmp/gem.txt 2>&1 || { tail -5 /tmp/gem.txt | sed 's/^/row: gem /'; }; }
GEM_PATH="$(ruby -e 'print Gem.user_dir'):$(gem env gempath 2>/dev/null)" ruby project.rb || { echo "row: NO PROJECT"; exit 1; }
sim=$(xcrun simctl list devices available -j | python3 -I -c 'import json,sys
d=json.load(sys.stdin)["devices"]; r=sorted(((k,x["udid"],x["name"]) for k,v in d.items() if "iOS" in k for x in v if x["name"].startswith("iPhone")),key=lambda t:[int(n) for n in t[0].split("iOS-")[1].split("-")]); print(r[-1][1], r[-1][0].split(".")[-1], r[-1][2])')
echo "row: simulator $sim"; id=${sim%% *}; xcrun simctl boot "$id" 2>/dev/null; xcrun simctl bootstatus "$id" -b > /dev/null 2>&1
xcodebuild test -project NotePct.xcodeproj -scheme NotePct -destination "id=$id" -derivedDataPath /tmp/dd CODE_SIGNING_ALLOWED=NO > /tmp/x.txt 2>&1; echo "row: test exit $?"
grep -aoE "row: .*" /tmp/x.txt; grep -aE "error:|Failing|failed:" /tmp/x.txt | head -12 | cut -c1-260 | sed 's/^/row: E /'
cp /tmp/ios-*.png ../../target/shots/ 2>/dev/null; xcrun simctl io "$id" screenshot ../../target/shots/end.png > /dev/null 2>&1; ls ../../target/shots | tr '\n' ' ' | sed 's/^/row: shots /'; echo; exit 0
