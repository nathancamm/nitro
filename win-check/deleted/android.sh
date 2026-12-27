#!/usr/bin/env bash
set -uo pipefail
export JAVA_HOME=$JAVA_HOME_17_X64
sdk=$ANDROID_HOME; m=$sdk/cmdline-tools/latest/bin/sdkmanager; yes | $m --licenses > /dev/null 2>&1
ndk=$(sed -n 's/^ndkVersion=//p' packages/mobile-core/android/core.properties)
$m "platforms;android-36" "platforms;android-37.0" "build-tools;37.0.0" "ndk;$ndk" > /tmp/sdk.log 2>&1 || { tail -5 /tmp/sdk.log; exit 1; }
scripts/mobile/build-android-core.sh --abi arm64-v8a --host --profile mobile-ci > /tmp/core.log 2>&1 || { tail -30 /tmp/core.log; exit 1; }
export ARDIA_MOBILE_PREBUILT=1
g() { (cd apps/android && ./gradlew --console=plain -Pardia.core.abis=arm64-v8a -Pardia.core.prebuilt=true --daemon --build-cache --parallel -PardiaBuildRoot=/tmp/android "$@"); }
N='com.ardia.browser.DownloadedNameTest'; P='com.ardia.browser.PrivateDownloadPublishingTest'; O='com.ardia.android.browse.*'
echo "== module"; g :engine:testDebugUnitTest --tests "$N" --tests "$P" > /tmp/e.log 2>&1; a=$?; grep -E '^e: |FAILED|BUILD|Error:|expected' /tmp/e.log | head -30
echo "== app"; g :app:testDebugUnitTest --tests "$O" > /tmp/a.log 2>&1; b=$?; grep -E '^e: |FAILED|BUILD|Error:|expected' /tmp/a.log | head -30
python3 - <<'PY'
import glob,re
n=f=0
for p in glob.glob("/tmp/android/**/TEST-*.xml",recursive=True):
    t=open(p).read(600); n+=int(re.search(r'tests="(\d+)"',t)[1]); f+=int(re.search(r'failures="(\d+)"',t)[1])
print("tests",n,"failures",f)
PY
[ $((a+b)) = 0 ] || exit 1
bad=0
counter() { python3 - "$2" "$3" "$4" <<'PY' || { echo "PATTERN $1"; bad=1; return; }
import sys
f,a,b=sys.argv[1:]; s=open(f).read(); assert s.count(a)==1; open(f+".kept","w").write(s); open(f,"w").write(s.replace(a,b))
PY
  g "$5" --tests "$6" > /tmp/c.log 2>&1; mv "$2.kept" "$2"
  if grep -q '^e: ' /tmp/c.log; then echo "NOBUILD $1"; grep '^e: ' /tmp/c.log | head -3; bad=1; elif grep -q ' FAILED$' /tmp/c.log; then echo "CAUGHT $1: $(grep ' FAILED$' /tmp/c.log | grep '>' | head -3 | tr '\n' ' ')"; else echo "MISSED $1"; bad=1; fi; }
S=packages/phone/android/src/main/java/com/ardia/browser/SystemDownloads.kt; D=apps/android/app/src/main/kotlin/com/ardia/android/browse/DownloadOpener.kt
counter 'the list is not looked at' apps/android/app/src/main/kotlin/com/ardia/android/browse/DownloadOpener.kt 'savedFile(record, listed, files.map' 'savedFile(record, emptyList(), files.map' :app:testDebugUnitTest com.ardia.android.browse.DownloadOpenerTest
counter 'alike files are not looked for' apps/android/app/src/main/kotlin/com/ardia/android/browse/DownloadOpener.kt '        ?: mine(savedFiles(resolver, null, null).filter { it.isCalled(record.fileName) })
' '' :app:testDebugUnitTest com.ardia.android.browse.DownloadOpenerTest
counter 'the size is not asked for' $D 'it.addedMs, it.bytes)' 'it.addedMs, null)' :app:testDebugUnitTest com.ardia.android.browse.DownloadOpenerTest
counter 'the row keeps the last count' apps/android/app/src/main/kotlin/com/ardia/android/browse/DownloadCenter.kt 'receivedBytes = outcome.bytes ?: maxOf(' 'receivedBytes = maxOf(' :app:testDebugUnitTest com.ardia.android.browse.DownloadRecordsTest
counter 'the row does not say its size is sure' apps/android/app/src/main/kotlin/com/ardia/android/browse/DownloadCenter.kt 'expectedBytes = outcome.bytes ?: record.expectedBytes)' 'expectedBytes = record.expectedBytes)' :app:testDebugUnitTest com.ardia.android.browse.DownloadRecordsTest
counter 'the download does not say its size' $S 'target, bytes = bytes)' 'target)' :engine:testDebugUnitTest "$N"
(cd apps/android && ./gradlew --stop > /dev/null 2>&1); [ $bad = 0 ] && echo "ALL AS EXPECTED"; exit $bad
