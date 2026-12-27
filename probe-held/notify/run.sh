#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")"; A="$HOME/Applications/NotePct.app"; mkdir -p "$A/Contents/MacOS" ../../target/shots
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>dev.test.notepct</string><key>CFBundleName</key><string>NotePct</string><key>CFBundleExecutable</key><string>notepct</string><key>CFBundlePackageType</key><string>APPL</string><key>LSUIElement</key><true/></dict></plist>
P
clang -fobjc-arc -framework AppKit -framework UserNotifications main.m -o "$A/Contents/MacOS/notepct" || { echo "row: COMPILE"; exit 1; }
codesign --force --sign - "$A"; /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$A"
U=gui/$(id -u); echo "row: before: $(launchctl print-disabled $U 2>/dev/null | grep -i notificationcenter | tr -d '\n')"; launchctl enable $U/com.apple.notificationcenterui.agent 2>&1 | sed 's/^/row: enable /'; launchctl bootstrap $U /System/Library/LaunchAgents/com.apple.notificationcenterui.plist 2>&1 | sed 's/^/row: bootstrap /'; launchctl kickstart $U/com.apple.notificationcenterui.agent 2>&1 | sed 's/^/row: kick /'; sleep 3; echo "row: running: $(pgrep -fl NotificationCenter | head -2 | tr '\n' ' ')"
open -n -g "$A" --stderr /tmp/note.txt --stdout /tmp/note2.txt; sleep 4; screencapture -x ../../target/shots/banner.png; sleep 5
S=../../target/shots
cat > /tmp/dump.applescript <<'Q'
on run
  set out to ""
  tell application "System Events" to tell (first process whose bundle identifier is "com.apple.notificationcenterui")
    set out to "windows " & (count of windows) & linefeed
    repeat with w in windows
      try
        set found to entire contents of w
        repeat with e in found
          try
            set r to role of e
            set t to ""
            try
              set t to value of e as text
            end try
            set d to ""
            try
              set d to description of e as text
            end try
            if t is not "" and t is not "missing value" or r is "AXGroup" and d is not "" and d is not "group" then set out to out & r & " | " & t & " | " & d & linefeed
          end try
        end repeat
      end try
    end repeat
  end tell
  return out
end run
Q
clock() { osascript -e 'tell application "System Events" to tell process "ControlCenter" to click menu bar item 1 of menu bar 1' > /tmp/osa.txt 2>&1; echo "row: clock: $(head -c 160 /tmp/osa.txt)"; }
dump() { perl -e "alarm 40; exec @ARGV" osascript /tmp/dump.applescript 2>&1 | grep -vE "^windows 0" | LC_ALL=C cut -c1-260 | sort -u | sed "s/^/row: $1 /" | head -60; }
clock; for t in 1 2 3 5 6; do sleep 3; screencapture -x $S/center-$t.png; done; dump open
osascript -e 'tell application "System Events" to tell (first process whose bundle identifier is "com.apple.notificationcenterui") to repeat with e in (entire contents of window 1)' -e 'try' -e 'if role of e is "AXGroup" and (description of e contains "NotePct" or description of e contains "50%") then perform action "AXPress" of e' -e 'end try' -e 'end repeat' > /tmp/exp.txt 2>&1; echo "row: expand: $(head -c 200 /tmp/exp.txt)"; sleep 3; screencapture -x $S/center-4.png; dump expanded
grep -E "delivered|provisional|macOS" /tmp/note.txt; log show --last 2m --style compact --predicate 'process == "usernoted" AND eventMessage CONTAINS "notepct"' 2>/dev/null | grep -c . | sed 's/^/row: log lines /'
exit 0
