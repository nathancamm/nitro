import pathlib
A=pathlib.Path("apps/android/app/src/main/kotlin/com/ardia/android"); T=pathlib.Path("apps/android/app/src/test/kotlin/com/ardia/android")
def sub(p,*prs):
    s=p.read_text()
    for a,b in prs:
        assert s.count(a)==1,(str(p),a,s.count(a)); s=s.replace(a,b)
    p.write_text(s)
sub(A/"browse/TabPictures.kt",("""    internal fun saves(id: String): Long? = generations[id]

    internal fun show(id: String, bitmap: Bitmap, started: Long, saves: Long?) =
        publication.show(started, isNewest = { generations[id] == saves }) { memory.put(id, bitmap.asImageBitmap()) }
""","""    internal class Showing(val started: Long, val saves: Long?, val turn: Long)

    private val turns = ConcurrentHashMap<String, Long>()

    internal fun willShow(id: String): Showing {
        val turn = nextGeneration.incrementAndGet()
        turns[id] = turn
        return Showing(images.generation, generations[id], turn)
    }

    internal fun show(id: String, bitmap: Bitmap, showing: Showing) =
        publication.show(showing.started, isNewest = { turns[id] == showing.turn && generations[id] == showing.saves }) {
            memory.put(id, bitmap.asImageBitmap())
        }
"""),("        generations.clear()\n","        generations.clear()\n        turns.clear()\n"),("        generations[id] = gen\n        publication.publish { memory.remove(id) }","        generations[id] = gen\n        turns.remove(id)\n        publication.publish { memory.remove(id) }"))
sub(A/"browse/Browser.kt",("""            val started = pictures.imageGeneration
            val saves = pictures.saves(page.id)
            pictureOf(page)?.let { pictures.show(page.id, it, started, saves) }
""","""            val showing = pictures.willShow(page.id)
            pictureOf(page)?.let { pictures.show(page.id, it, showing) }
"""))
sub(A/"ui/DeckTransition.kt",("    fun currentProgress(): Float {","    val isReturning: Boolean get() = active?.phase == DeckTransitionPhase.ReturningToPage\n\n    fun currentProgress(): Float {"))
sub(A/"ui/DeckPull.kt",("        preparePicture { if (pulling && gesture == mine) transition.beginPull() }\n","""        if (transition.isReturning) {
            transition.beginPull()
        } else {
            preparePicture { if (pulling && gesture == mine) transition.beginPull() }
        }
"""),("@Composable\ninternal fun rememberDeckPull","""internal fun Modifier.outOfReachWhilePulled(transition: DeckTransitionController): Modifier =
    if (transition.isPulled) {
        clearAndSetSemantics {}.focusProperties { onEnter = { cancelFocusChange() } }.focusGroup()
    } else {
        this
    }

internal fun Modifier.catchesReturningPage(transition: DeckTransitionController, pull: DeckPull, barHeight: Dp): Modifier =
    pointerInput(transition, pull, barHeight) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            down.consume()
            val catches = transition.isReturning && down.position.y >= size.height - barHeight.toPx()
            if (catches) pull.begin()
            try {
                while (true) {
                    val changes = awaitPointerEvent().changes
                    val change = changes.firstOrNull { it.id == down.id }
                    val up = -(change?.positionChange()?.y ?: 0f)
                    val taken = change == null || change.isConsumed
                    changes.forEach { it.consume() }
                    if (taken) break
                    if (catches) pull.by(up)
                    if (change?.pressed == false) {
                        if (catches) pull.end()
                        break
                    }
                }
            } finally {
                if (catches) pull.cancel()
            }
        }
    }

@Composable
internal fun rememberDeckPull"""),
("import androidx.compose.runtime.Composable\n","import androidx.compose.foundation.focusGroup\nimport androidx.compose.foundation.gestures.awaitEachGesture\nimport androidx.compose.foundation.gestures.awaitFirstDown\nimport androidx.compose.runtime.Composable\n"),
("import androidx.compose.ui.hapticfeedback.HapticFeedback\n","import androidx.compose.ui.Modifier\nimport androidx.compose.ui.focus.focusProperties\nimport androidx.compose.ui.hapticfeedback.HapticFeedback\n"),
("import androidx.compose.ui.platform.LocalDensity\nimport androidx.compose.ui.platform.LocalHapticFeedback\n","import androidx.compose.ui.input.pointer.pointerInput\nimport androidx.compose.ui.input.pointer.positionChange\nimport androidx.compose.ui.platform.LocalDensity\nimport androidx.compose.ui.platform.LocalHapticFeedback\nimport androidx.compose.ui.semantics.clearAndSetSemantics\nimport androidx.compose.ui.unit.Dp\n"))
sub(A/"ui/TabDeck.kt",("Modifier.fillMaxSize().then(if (transition.isPulled) Modifier.clearAndSetSemantics {} else Modifier).background(scheme.surface)","Modifier.fillMaxSize().outOfReachWhilePulled(transition).background(scheme.surface)"),
("    if (transition.isPulled) Box(Modifier.fillMaxSize().blockPreviewTouches())\n","""    if (transition.isPulled) {
        val pull = rememberDeckPull(browser, transition)
        Box(Modifier.fillMaxSize().catchesReturningPage(transition, pull, navigation + Bar.inset + Bar.height))
    }
"""))
D=T/"ui/DeckPullTest.kt"
sub(D,("""        pull.begin()
        pictureIsReady()
        assertEquals(DeckTransitionPhase.PullingDeck, transition.active?.phase)
    }
}""","""        pull.begin()
        assertEquals("no new picture is needed", 0, pictures.size)
        assertEquals(DeckTransitionPhase.PullingDeck, transition.active?.phase)
    }
}"""),
("""assertTrue("$case moves the page without a picture", what == Happens.FIRST_PICTURE || what == Happens.LAST_PICTURE)""","""assertTrue("$case moves the page without a picture", what == Happens.FIRST_PICTURE || what == Happens.LAST_PICTURE || had == DeckTransitionPhase.ReturningToPage)
                if (what == Happens.TOUCHES && had == DeckTransitionPhase.ReturningToPage) assertEquals("$case lets the page slip", DeckTransitionPhase.PullingDeck, now)"""))
s=D.read_text(); a=s.index("    @Test\n    fun aScreenReaderCannotClose"); b=s.index("    @Test\n    fun aNewSwipeTakes"); s=s[:a]+s[b:]; s=s.replace("import java.io.File\n",""); D.write_text(s)
(T/"browse/PulledPictureTest.kt").write_text('''package com.ardia.android.browse

import android.app.Application
import android.graphics.Bitmap
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class PulledPictureTest {
    private val pictures = TabPictures(RuntimeEnvironment.getApplication())

    private fun picture(width: Int) = Bitmap.createBitmap(width, 10, Bitmap.Config.ARGB_8888)

    private fun shownWidth() = pictures.cached("t1")?.width

    @Test
    fun theNewestSwipesPictureStaysWhicheverIsReadyFirst() {
        for (olderFirst in listOf(true, false)) {
            val older = pictures.willShow("t1")
            val newer = pictures.willShow("t1")
            val ready = listOf(1 to older, 2 to newer)
            for ((width, showing) in if (olderFirst) ready else ready.reversed()) pictures.show("t1", picture(width), showing)
            assertEquals("the older one first: $olderFirst", 2, shownWidth())
        }
    }

    @Test
    fun aPictureThatWasSavedMeanwhileStays() = runBlocking {
        val swipe = pictures.willShow("t1")
        pictures.save("t1", picture(3), pictures.imageGeneration)
        pictures.show("t1", picture(1), swipe)
        assertEquals(3, shownWidth())
    }

    @Test
    fun aClosedTabGetsNoPicture() = runBlocking {
        val swipes = listOf(pictures.willShow("t1"), pictures.willShow("t1"))
        pictures.forget("t1")
        for (swipe in swipes) pictures.show("t1", picture(1), swipe)
        assertEquals(null, shownWidth())
        val swipe = pictures.willShow("t1")
        pictures.clear()
        pictures.show("t1", picture(1), swipe)
        assertEquals(null, shownWidth())
    }
}
''')
(T/"ui/PulledDeckTest.kt").write_text('''package com.ardia.android.ui

import android.app.Application
import android.os.Looper
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import java.io.File
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class PulledDeckTest {
    @get:Rule
    val frames = ComposeFrames()

    private val still = object : HapticFeedback {
        override fun performHapticFeedback(hapticFeedbackType: HapticFeedbackType) = Unit
    }
    private val transition = DeckTransitionController().apply { placeOfPulledPage = { pulledPlace } }
    private var opened = 0
    private var pictures = 0
    private val pull = DeckPull(transition, density = 1f, still, preparePicture = { pictures += 1 }, openDeck = { opened += 1 })
    private lateinit var activity: ComponentActivity
    private var height = 0f

    private fun idle() = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(50))

    private fun showTheLayerOverTheTabs() {
        activity = Robolectric.buildActivity(ComponentActivity::class.java).setup().get()
        activity.setContent {
            val bar = with(LocalDensity.current) { 60f.toDp() }
            Box(Modifier.fillMaxSize().catchesReturningPage(transition, pull, bar))
        }
        idle()
        height = activity.window.decorView.height.toFloat()
    }

    private fun swipeUpFrom(y: Float, ends: Int) {
        var at = 0L
        fun touch(action: Int, y: Float) {
            val event = MotionEvent.obtain(0L, at, action, 100f, y, 0)
            activity.window.decorView.dispatchTouchEvent(event)
            event.recycle()
            at += 16L
        }
        touch(MotionEvent.ACTION_DOWN, y)
        for (step in 1..5) touch(MotionEvent.ACTION_MOVE, y - step * 20f)
        touch(ends, y - 100f)
        idle()
    }

    private fun returning() {
        transition.beginPull()
        transition.endPull()
        assertTrue(transition.isReturning)
    }

    @Test
    fun aSecondSwipeFromTheBarCatchesThePageThatGoesBack() {
        showTheLayerOverTheTabs()
        returning()
        swipeUpFrom(height - 20f, MotionEvent.ACTION_UP)
        assertEquals(1, opened)
        assertEquals(DeckTransitionPhase.PullingDeck, transition.active?.phase)
        assertEquals("the page still has its picture", 0, pictures)
    }

    @Test
    fun aCaughtPageGoesBackWhenTheSystemTakesTheTouch() {
        showTheLayerOverTheTabs()
        returning()
        swipeUpFrom(height - 20f, MotionEvent.ACTION_CANCEL)
        assertEquals(0, opened)
        assertTrue(transition.isReturning)
    }

    @Test
    fun aSwipeOverTheTabsCatchesNothing() {
        showTheLayerOverTheTabs()
        returning()
        swipeUpFrom(height / 2f, MotionEvent.ACTION_UP)
        assertEquals(0, opened)
        assertTrue(transition.isReturning)
    }

    @Test
    fun aSecondFingerNeverTakesThePageFromTheFirst() {
        showTheLayerOverTheTabs()
        transition.beginPull()
        val held = transition.active
        swipeUpFrom(height - 20f, MotionEvent.ACTION_UP)
        assertEquals(0, opened)
        assertEquals(held, transition.active)
    }

    @Test
    fun aKeyboardReachesTheTabsOnlyOnceTheyAreOpen() {
        val reached = mutableSetOf<String>()
        activity = Robolectric.buildActivity(ComponentActivity::class.java).setup().get()
        activity.setContent {
            Column {
                @androidx.compose.runtime.Composable
                fun Button(name: String) = Box(Modifier.size(20.dp).onFocusChanged { if (it.isFocused) reached += name }.focusable())
                Button("before")
                Box(Modifier.outOfReachWhilePulled(transition)) { Button("Close Tab") }
                Button("after")
            }
        }
        idle()
        val tab = {
            repeat(6) {
                for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) activity.dispatchKeyEvent(KeyEvent(action, KeyEvent.KEYCODE_TAB))
                idle()
            }
        }
        transition.beginPull()
        idle()
        tab()
        assertEquals(setOf("before", "after"), reached)
        transition.cancel()
        idle()
        tab()
        assertEquals(setOf("before", "after", "Close Tab"), reached)
    }

    @Test
    fun theTabsUseBoth() {
        val deck = File("src/main/kotlin/com/ardia/android/ui/TabDeck.kt").readText().substringAfter("fun TabDeck(").substringBefore("\\n}\\n")
        assertTrue("Box(Modifier.fillMaxSize().outOfReachWhilePulled(transition)" in deck)
        assertTrue(".catchesReturningPage(transition, pull, navigation + Bar.inset + Bar.height)" in deck)
    }
}
''')
import shlex
c=pathlib.Path("win-check/pull/android.sh"); L=c.read_text().splitlines(True)
L=[l for l in L if not l.startswith(("counter 'a screen reader","counter 'a swipe writes"))]
s="".join(L)
s=s.replace("--tests 'com.ardia.android.browse.PicturePublicationTest'","--tests 'com.ardia.android.browse.PicturePublicationTest' --tests 'com.ardia.android.browse.PulledPictureTest'")
R="apps/android/app/src/main/kotlin/com/ardia/android/"
rows=[("a swipe writes to the disk","browse/Browser.kt","pictureOf(page)?.let { pictures.show(page.id, it, showing) }","pictureOf(page)?.let { pictures.save(page.id, it, showing.started) }","browse.PicturePublicationTest"),
("the slower picture wins","browse/TabPictures.kt","turns[id] == showing.turn && ","","browse.PulledPictureTest"),
("a saved picture is replaced","browse/TabPictures.kt"," && generations[id] == showing.saves","","browse.PulledPictureTest"),
("a closed tab gets a picture","browse/TabPictures.kt","        turns.remove(id)\n        publication","        generations.remove(id)\n        publication","browse.PulledPictureTest"),
("a keyboard reaches the tabs","ui/DeckPull.kt",".focusProperties { onEnter = { cancelFocusChange() } }","","ui.PulledDeckTest"),
("the page that goes back is out of reach","ui/DeckPull.kt","if (catches) pull.begin()","","ui.PulledDeckTest"),
("a second finger takes the page","ui/DeckPull.kt","transition.isReturning && down","down","ui.PulledDeckTest"),
("the whole screen catches","ui/DeckPull.kt"," && down.position.y >= size.height - barHeight.toPx()","","ui.PulledDeckTest"),
("a caught page stays when the touch is taken","ui/DeckPull.kt","                if (catches) pull.cancel()\n","","ui.PulledDeckTest"),
("catching waits for a new picture","ui/DeckPull.kt","if (transition.isReturning) {","if (false) {","ui.DeckPullTest")]
for n,f,a,b,t in rows: assert (pathlib.Path(R+f)).read_text().count(a)==1,n
m="(cd apps/android && ./gradlew --stop"; assert s.count(m)==1
s=s.replace(m,"".join("counter %s %s %s %s :app:testDebugUnitTest com.ardia.android.%s\n"%(shlex.quote(n),R+f,shlex.quote(a),shlex.quote(b),t) for n,f,a,b,t in rows)+m)
c.write_text(s)
