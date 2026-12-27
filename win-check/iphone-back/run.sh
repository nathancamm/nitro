#!/usr/bin/env bash
set -uo pipefail
T=apps/iphone/ArdiaRuntime/Tests/ArdiaRuntimeTests
cp win-check/iphone-back/ComesBackTests.swift $T/
sed -i '' 's/Cache-Control: no-store/Cache-Control: max-age=600/' $T/PageTitleCommitTests.swift
device="$(xcrun simctl list devices available -j | python3 -I -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print(next(x["udid"] for k,v in d.items() if "iOS" in k for x in v if x["name"].startswith("iPhone")))')"
echo "device $device"; xcrun simctl boot "$device" || true
work=$(mktemp -d)
scripts/ci/rustup.sh target add aarch64-apple-ios-sim || { echo "no simulator target"; exit 1; }
scripts/mobile/build-core.sh --force --sim-only --profile mobile-ci > "$work/core" 2>&1 || { tail -60 "$work/core"; exit 1; }
cd apps/iphone/ArdiaRuntime || exit 1
args=(-scheme ArdiaRuntime SWIFT_SUPPRESS_WARNINGS=NO -destination "id=$device" -derivedDataPath "$work/dd" COMPILER_INDEX_STORE_ENABLE=NO)
xcodebuild build-for-testing "${args[@]}" > "$work/build" 2>&1 || { grep -E "error:" -A6 "$work/build" | head -80; tail -15 "$work/build"; exit 1; }
xcrun simctl bootstatus "$device" -b > /dev/null
xcodebuild test-without-building "${args[@]}" -only-testing:ArdiaRuntimeTests/ComesBackTests > "$work/test" 2>&1; code=$?
grep -aE "^BACK|recorded an issue|Test .*(passed|failed)|Test run|error:|timed out" "$work/test" | grep -v ProcessAssertion | cut -c1-500 | awk '!s[$0]++' | head -60
echo "xcodebuild exit $code"; exit $code
