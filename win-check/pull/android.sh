#!/usr/bin/env bash
set -uo pipefail
export JAVA_HOME=$JAVA_HOME_17_X64
sdk=$ANDROID_HOME; m=$sdk/cmdline-tools/latest/bin/sdkmanager; yes | $m --licenses > /dev/null 2>&1
ndk=$(sed -n 's/^ndkVersion=//p' packages/mobile-core/android/core.properties)
$m "platforms;android-36" "platforms;android-37.0" "build-tools;37.0.0" "ndk;$ndk" > /tmp/sdk.log 2>&1 || { tail -5 /tmp/sdk.log; exit 1; }
scripts/mobile/build-android-core.sh --abi arm64-v8a --host --profile mobile-ci > /tmp/core.log 2>&1 || { tail -30 /tmp/core.log; exit 1; }
export ARDIA_MOBILE_PREBUILT=1
bash win-check/lints.sh > /tmp/lints.out 2>&1 & lints=$!
g() { (cd apps/android && ./gradlew --console=plain -Pardia.core.abis=arm64-v8a -Pardia.core.prebuilt=true --daemon --build-cache --parallel -PardiaBuildRoot=/tmp/android "$@"); }
N='com.ardia.browser.DownloadedNameTest'; P='com.ardia.browser.PrivateDownloadPublishingTest'; O='com.ardia.android.ui.*'
a=0
echo "== app"; g :app:testDebugUnitTest --tests "$O" --tests 'com.ardia.android.browse.PicturePublicationTest' --tests 'com.ardia.android.browse.PulledPictureTest' --tests 'com.ardia.android.browse.ExitClearFilesTest' --tests 'com.ardia.android.ImageTrimGuardTest' > /tmp/a.log 2>&1; b=$?; grep -E '^e: |FAILED|BUILD|Error:|expected' /tmp/a.log | head -30
python3 - <<'PY'
import glob,re
n=f=0
for p in glob.glob("/tmp/android/**/TEST-*.xml",recursive=True):
    t=open(p).read(600); n+=int(re.search(r'tests="(\d+)"',t)[1]); f+=int(re.search(r'failures="(\d+)"',t)[1])
print("tests",n,"failures",f)
PY
wait $lints; l=$?; echo "== lints $l"; cat /tmp/lints.out
[ $((a+b+l)) = 0 ] || exit 1
bad=0
counter() { python3 - "$2" "$3" "$4" <<'PY' || { echo "PATTERN $1"; bad=1; return; }
import sys
f,a,b=sys.argv[1:]; s=open(f).read(); assert s.count(a)==1; open(f+".kept","w").write(s); open(f,"w").write(s.replace(a,b))
PY
  g "$5" --tests "$6" > /tmp/c.log 2>&1; mv "$2.kept" "$2"
  if grep -q '^e: ' /tmp/c.log; then echo "NOBUILD $1"; grep '^e: ' /tmp/c.log | head -3; bad=1; elif grep -q ' FAILED$' /tmp/c.log; then echo "CAUGHT $1: $(grep -oE '[A-Za-z]+ FAILED$' /tmp/c.log | sort -u | cut -d' ' -f1 | tr '\n' ' ') $(grep -q 'noOrderOfEventsLeavesThePageHalfway FAILED' /tmp/c.log && echo '[EXHAUSTIVE]' || echo '[examples only]')"; else echo "MISSED $1"; bad=1; fi; }
counter 'the old distance' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt $'const val OPENS_AT_DP = 36f' $'const val OPENS_AT_DP = 40f' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'no vibration on the way back' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt $'        armed = opens\n' $'        armed = opens\n        if (!opens) return\n' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'a short pull keeps the tabs open' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt $'if (armed) openDeck() else transition.endPull()' $'if (armed) openDeck()' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'an interrupted swipe stays' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt $'        pulling = false\n        transition.endPull()\n' $'        pulling = false\n' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'the finger can only go up' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt $'travel += up\n' $'travel += maxOf(up, 0f)\n' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'a returning page is ignored' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckTransition.kt 'if (active != null && !returning) return' 'if (active != null) return' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'letting go always opens the tabs' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'if (armed) openDeck() else transition.endPull()' 'openDeck()' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'the page flies to the middle of the grid' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckTransition.kt 'if (!(isPulled || current.phase == DeckTransitionPhase.EnteringDeck)' 'if (!(current.phase == DeckTransitionPhase.EnteringDeck)' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'letting go forgets the place in the grid' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckTransition.kt 'pose = pose ?: DeckTransitionPose(' 'pose = DeckTransitionPose(' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'a second swipe forgets the place in the grid' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckTransition.kt 'val pose = pulledPose(place.tab, place.pageFrame) ?: DeckTransitionPose(' 'val pose = DeckTransitionPose(' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'an older picture replaces a newer one' apps/android/app/src/main/kotlin/com/ardia/android/browse/PicturePublication.kt 'if (isNewest()) publish(cache)' 'publish(cache)' :app:testDebugUnitTest com.ardia.android.browse.PicturePublicationTest
counter 'a bar that leaves keeps the page in the hand' apps/android/app/src/main/kotlin/com/ardia/android/ui/TabSwipe.kt '                    giveUp?.invoke()
' '' :app:testDebugUnitTest com.ardia.android.ui.BarGestureEndsTest
counter 'a bar that leaves keeps the sideways swipe' apps/android/app/src/main/kotlin/com/ardia/android/ui/TabSwipe.kt 'giveUp = pager::cancelDrag' 'giveUp = null' :app:testDebugUnitTest com.ardia.android.ui.BarGestureEndsTest
counter 'another pull is given up instead' apps/android/app/src/main/kotlin/com/ardia/android/ui/TabSwipe.kt 'giveUp = pulled?.let { it::cancel }' 'giveUp = { currentPull?.cancel() }' :app:testDebugUnitTest com.ardia.android.ui.BarGestureEndsTest
counter 'lifting the finger gives up too' apps/android/app/src/main/kotlin/com/ardia/android/ui/TabSwipe.kt '                            giveUp = null
                            when' '                            when' :app:testDebugUnitTest com.ardia.android.ui.BarGestureEndsTest
counter 'a swipe writes to the disk' apps/android/app/src/main/kotlin/com/ardia/android/browse/Browser.kt 'pictureOf(page)?.let { pictures.show(page.id, it, showing) }' 'pictureOf(page)?.let { pictures.save(page.id, it, showing.started, pictures.clears(), page.isPrivate) }' :app:testDebugUnitTest com.ardia.android.browse.PicturePublicationTest
counter 'the slower picture wins' apps/android/app/src/main/kotlin/com/ardia/android/browse/TabPictures.kt 'turns[id] == showing.turn && ' '' :app:testDebugUnitTest com.ardia.android.browse.PulledPictureTest
counter 'a saved picture is replaced' apps/android/app/src/main/kotlin/com/ardia/android/browse/TabPictures.kt ' && generations[id] == showing.saves' '' :app:testDebugUnitTest com.ardia.android.browse.PulledPictureTest
counter 'a closed tab gets a picture' apps/android/app/src/main/kotlin/com/ardia/android/browse/TabPictures.kt $'        generations[id] = gen\n        turns.remove(id)\n' '' :app:testDebugUnitTest com.ardia.android.browse.PulledPictureTest
counter 'a keyboard reaches the tabs' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt '.focusProperties { onEnter = { cancelFocusChange() } }' '' :app:testDebugUnitTest com.ardia.android.ui.PulledDeckTest
counter 'the page that goes back is out of reach' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'if (catches) pull.begin()' '' :app:testDebugUnitTest com.ardia.android.ui.PulledDeckTest
counter 'a second finger takes the page' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'transition.isReturning && down' down :app:testDebugUnitTest com.ardia.android.ui.PulledDeckTest
counter 'the whole screen catches' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt ' && down.position.y >= size.height - barHeight.toPx()' '' :app:testDebugUnitTest com.ardia.android.ui.PulledDeckTest
counter 'a caught page stays when the touch is taken' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt '                if (catches) pull.cancel()
' '' :app:testDebugUnitTest com.ardia.android.ui.PulledDeckTest
counter 'a caught page keeps going back' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'caughtAt = if (transition.isReturning) transition.currentProgress().coerceIn(0f, 1f) else 0f' 'caughtAt = 0f' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'the last finger moves the page' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'changes.firstOrNull { it.id == down.id }' 'changes.lastOrNull()' :app:testDebugUnitTest com.ardia.android.ui.PulledDeckTest
counter 'a late picture still moves the page' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'if (pulling && gesture == mine && transition' 'if (transition' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'the picture of an earlier swipe counts' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'pulling && gesture == mine && ' 'pulling && ' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'another tab is pulled' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt ' && transition.placeOfPulledPage()?.tab?.id == tab' '' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'catching waits for a new picture' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt '        if (transition.isReturning) return transition.beginPull()
' '' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
counter 'Reduce Motion takes a picture' apps/android/app/src/main/kotlin/com/ardia/android/ui/DeckPull.kt 'val tab = transition.placeOfPulledPage()?.tab?.id ?: return
' 'val tab = transition.placeOfPulledPage()?.tab?.id
' :app:testDebugUnitTest com.ardia.android.ui.DeckPullTest
(cd apps/android && ./gradlew --stop > /dev/null 2>&1); [ $bad = 0 ] && echo "ALL AS EXPECTED"; exit $bad
