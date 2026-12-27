import pathlib
A=pathlib.Path("apps/android/app/src/main/kotlin/com/ardia/android"); T=pathlib.Path("apps/android/app/src/test/kotlin/com/ardia/android")
def sub(p,*prs):
    s=p.read_text()
    for a,b in prs:
        assert s.count(a)==1,(p,a,s.count(a)); s=s.replace(a,b)
    p.write_text(s)
sub(A/"browse/PicturePublication.kt",("    suspend fun save(","""    fun show(started: Long, isNewest: () -> Boolean, cache: () -> Unit) {
        images.retain(started) {
            if (isNewest()) publish(cache)
        }
    }

    suspend fun save("""))
sub(A/"browse/TabPictures.kt",("    suspend fun save(","""    internal fun saves(id: String): Long? = generations[id]

    internal fun show(id: String, bitmap: Bitmap, started: Long, saves: Long?) =
        publication.show(started, isNewest = { generations[id] == saves }) { memory.put(id, bitmap.asImageBitmap()) }

    suspend fun save("""))
sub(A/"browse/Browser.kt",("        val picture = shownPageState.value?.let(::capture) ?: return ready()\n        scope.launch {\n","""        val page = shownPageState.value ?: return ready()
        val picture = scope.launch {
            val started = pictures.imageGeneration
            val saves = pictures.saves(page.id)
            pictureOf(page)?.let { pictures.show(page.id, it, started, saves) }
        }
        scope.launch {
"""),("""            val width = TabPictures.captureWidth(page.view.value)
            val shot = runCatching { page.snapshot(width, true) }.getOrNull() ?: return@launch
            val file = pictures.save(id, shot.bitmap, started) ?: return@launch
""","""            val file = pictures.save(id, pictureOf(page) ?: return@launch, started) ?: return@launch
"""),("    private fun capture(page: Page): Job {","""    private suspend fun pictureOf(page: Page): Bitmap? =
        runCatching { page.snapshot(TabPictures.captureWidth(page.view.value), true) }.getOrNull()?.bitmap

    private fun capture(page: Page): Job {"""))
sub(A/"ui/DeckTransition.kt",("""        val from = currentProgress().coerceIn(0f, 1f)
        serial += 1L
        active = ActiveDeckTransition(
            serial = serial,
            phase = DeckTransitionPhase.PullingDeck,
            tab = place.tab,
            pose = DeckTransitionPose(pageFrame = place.pageFrame, cardFrame = place.cardFrame, cardCornerDp = place.cardCornerDp),
""","""        val from = currentProgress().coerceIn(0f, 1f)
        val pose = pulledPose(place.tab, place.pageFrame) ?: DeckTransitionPose(pageFrame = place.pageFrame, cardFrame = place.cardFrame, cardCornerDp = place.cardCornerDp)
        serial += 1L
        active = ActiveDeckTransition(
            serial = serial,
            phase = DeckTransitionPhase.PullingDeck,
            tab = place.tab,
            pose = pose,
"""),("    fun beginPull() {","""    private fun pulledPose(tab: Tab, pageFrame: DeckRect): DeckTransitionPose? =
        active?.takeIf { isPulled && it.tab.id == tab.id && it.pose.pageFrame == pageFrame }?.pose

    fun beginPull() {"""),("""        val start = if (continuing) currentProgress().coerceIn(0f, 1f) else 0f
        serial += 1L
        active = ActiveDeckTransition(
            serial = serial,
            phase = DeckTransitionPhase.EnteringDeck,
            tab = tab,
            pose = DeckTransitionPose(
""","""        val start = if (continuing) currentProgress().coerceIn(0f, 1f) else 0f
        val pose = pulledPose(tab, pageFrame)
        serial += 1L
        active = ActiveDeckTransition(
            serial = serial,
            phase = DeckTransitionPhase.EnteringDeck,
            tab = tab,
            pose = pose ?: DeckTransitionPose(
"""),("        if (current.phase != DeckTransitionPhase.EnteringDeck || current.tab.id != tabId) return","        if (!(isPulled || current.phase == DeckTransitionPhase.EnteringDeck) || current.tab.id != tabId) return"))
sub(A/"ui/TabDeck.kt",("    Box(Modifier.fillMaxSize().background(scheme.surface)) {\n        if (!LocalMaterialDesign","    Box(Modifier.fillMaxSize().then(if (transition.isPulled) Modifier.clearAndSetSemantics {} else Modifier).background(scheme.surface)) {\n        if (!LocalMaterialDesign"))
sub(T/"browse/PicturePublicationTest.kt",("class PicturePublicationTest {\n","""class PicturePublicationTest {
    @Test
    fun aPictureThatIsOnlyShownNeverReplacesANewerOneOrComesBackAfterATrim() {
        for (newest in listOf(true, false)) for (trim in listOf(true, false)) {
            var cached = "before"
            val images = ImageTrim { cached = "trimmed" }
            val publication = PicturePublication(images)
            val started = images.generation
            if (trim) images.trim(ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN)
            publication.show(started, isNewest = { newest }) { cached = "shown" }
            assertEquals(if (trim) "trimmed" else if (newest) "shown" else "before", cached)
            assertEquals(if (newest && !trim) 1L else 0L, publication.revision.value)
        }
    }

    @Test
    fun aSwipeUpThatIsNotFinishedWritesNoPictureToTheDisk() {
        val browser = File("src/main/kotlin/com/ardia/android/browse/Browser.kt").readText()
        val pulled = browser.substringAfter("internal fun pictureShownPage(").substringBefore("\\n    }\\n")
        assertTrue("pictures.show(" in pulled)
        assertFalse("capture(page)" in pulled || "pictures.save(" in pulled || "::capture" in pulled)
        assertEquals("one place saves pictures", 1, browser.split("pictures.save(").size - 1)
        val shown = File("src/main/kotlin/com/ardia/android/browse/TabPictures.kt").readText().substringAfter("internal fun show(").substringBefore("suspend fun save(")
        assertFalse("write(" in shown || "File(" in shown)
    }

"""),("import kotlinx.coroutines.runBlocking\n","import java.io.File\nimport kotlinx.coroutines.runBlocking\n"),("import org.junit.Assert.assertNull\n","import org.junit.Assert.assertFalse\nimport org.junit.Assert.assertNull\nimport org.junit.Assert.assertTrue\n"))
D=T/"ui/DeckPullTest.kt"
sub(D,("OTHER_PAGE, BACK_FROM_TABS }","OTHER_PAGE, BACK_FROM_TABS, TILE_IS_PLACED }"),
("        var swipe = 0\n","        var swipe = 0\n        var tilePlaced = false\n"),
("            Happens.BACK_FROM_TABS -> inTabs && !transition.isPulled\n","            Happens.BACK_FROM_TABS -> inTabs && !transition.isPulled\n            Happens.TILE_IS_PLACED -> transition.active != null && !tilePlaced\n"),
("                Happens.BACK_FROM_TABS -> { inTabs = false; transition.cancel() }\n            }\n","                Happens.BACK_FROM_TABS -> { inTabs = false; transition.cancel() }\n                Happens.TILE_IS_PLACED -> { tilePlaced = true; transition.retargetCard(\"t1\", tile, 15f) }\n            }\n            if (!inTabs && transition.active == null) tilePlaced = false\n"),
("transition.active?.phase, waiting.map { it.first == swipe })","transition.active?.phase, waiting.map { it.first == swipe }, tilePlaced)"),
("                if (what == Happens.LETS_GO) assertEquals(case","                phone.transition.active?.let { assertEquals(\"$case sends the page past its place in the grid\", if (phone.tilePlaced) tile else place.cardFrame, it.pose.cardFrame) }\n                if (what == Happens.LETS_GO) assertEquals(case"),
("    private val transition = DeckTransitionController()","    private val tile = DeckRect(24f, 500f, 460f, 900f)\n    private val transition = DeckTransitionController()"),
("    @Test\n    fun aNewSwipeTakes","""    @Test
    fun aScreenReaderCannotCloseTabsBehindThePageInTheHand() {
        val deck = File("src/main/kotlin/com/ardia/android/ui/TabDeck.kt").readText()
        val content = deck.substringAfter("fun TabDeck(").substringBefore("BoxWithConstraints(").substringAfterLast("    Box(Modifier.fillMaxSize()").substringBefore("\\n")
        assertTrue(content, content.startsWith(".then(if (transition.isPulled) Modifier.clearAndSetSemantics {} else Modifier)"))
    }

    @Test
    fun aNewSwipeTakes"""),
("import org.junit.Assert.assertEquals\n","import java.io.File\nimport org.junit.Assert.assertEquals\n"))
c=pathlib.Path("win-check/pull/android.sh"); s=c.read_text()
s=s.replace(''' --tests "$O" > /tmp/a.log''',''' --tests "$O" --tests 'com.ardia.android.browse.PicturePublicationTest' --tests 'com.ardia.android.browse.ExitClearFilesTest' --tests 'com.ardia.android.ImageTrimGuardTest' > /tmp/a.log''')
R="apps/android/app/src/main/kotlin/com/ardia/android/"
new=[("the page flies to the middle of the grid","ui/DeckTransition.kt","if (!(isPulled || current.phase == DeckTransitionPhase.EnteringDeck)","if (!(current.phase == DeckTransitionPhase.EnteringDeck)","ui.DeckPullTest"),
("letting go forgets the place in the grid","ui/DeckTransition.kt","pose = pose ?: DeckTransitionPose(","pose = DeckTransitionPose(","ui.DeckPullTest"),
("a second swipe forgets the place in the grid","ui/DeckTransition.kt","val pose = pulledPose(place.tab, place.pageFrame) ?: DeckTransitionPose(","val pose = DeckTransitionPose(","ui.DeckPullTest"),
("a screen reader reaches the tabs","ui/TabDeck.kt",".then(if (transition.isPulled) Modifier.clearAndSetSemantics {} else Modifier)","","ui.DeckPullTest"),
("a swipe writes to the disk","browse/Browser.kt","pictureOf(page)?.let { pictures.show(page.id, it, started, saves) }","pictureOf(page)?.let { pictures.save(page.id, it, started) }","browse.PicturePublicationTest"),
("an older picture replaces a newer one","browse/PicturePublication.kt","if (isNewest()) publish(cache)","publish(cache)","browse.PicturePublicationTest")]
import shlex
lines="".join("counter %s %s %s %s :app:testDebugUnitTest com.ardia.android.%s\n"%(shlex.quote(n),R+f,shlex.quote(a),shlex.quote(b),t) for n,f,a,b,t in new)
s=s.replace("(cd apps/android && ./gradlew --stop",lines+"(cd apps/android && ./gradlew --stop"); c.write_text(s)
for n,f,a,b,t in new: assert (pathlib.Path(R+f).read_text()).count(a)==1,n
