package com.ardia.android.sync

import android.provider.DocumentsContract
import com.ardia.mobile.SyncFolderException
import java.io.File
import java.io.FileNotFoundException
import java.nio.file.Files
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class LeftoversTest {
    private val device = Files.createTempDirectory("leftovers").toFile()
    private val sealed = ByteArray(3000) { (it * 7).toByte() }
    private val tree = DocumentsContract.buildTreeDocumentUri(NEXTCLOUD, UploadingFolder.ROOT).toString()
    private var clock = 1_000_000L
    private var tries = 0

    @After
    fun removeFiles() {
        device.deleteRecursively()
    }

    private fun cloud(): UploadingFolder.Cloud {
        device.listFiles()?.forEach { it.deleteRecursively() }
        return UploadingFolder.Cloud(File(device, "cloud").apply { mkdirs() }, 1, 1, true).also { UploadingFolder.open(NEXTCLOUD, it) }
    }

    private fun saved() = Leftovers(File(device, "leftovers.json"))

    private fun folder(leftovers: Leftovers = saved()) =
        DocumentSyncFolder(RuntimeEnvironment.getApplication().contentResolver, SyncFolderPlace(tree, null, "Sync"), now = { clock }, pause = {}, leftovers = leftovers)

    private fun refuses(cloud: UploadingFolder.Cloud, times: Int, how: () -> Exception = { FileNotFoundException("offline") }) {
        tries = 0
        cloud.removing = { if (++tries <= times) throw how() }
    }

    private fun failHalfway(cloud: UploadingFolder.Cloud, folder: DocumentSyncFolder) {
        cloud.failsToWrite = true
        assertThrows(SyncFolderException.Unavailable::class.java) { folder.write("scope.nns", sealed) }
        cloud.failsToWrite = false
        awaitWorkers()
    }

    private fun stopWhileCreating(cloud: UploadingFolder.Cloud, folder: DocumentSyncFolder) {
        cloud.creating = { folder.cancelAll() }
        assertThrows(SyncFolderException.TimedOut::class.java) { folder.write("scope.nns", sealed) }
        cloud.creating = {}
        awaitWorkers()
        folder.resume()
    }

    @Test
    fun anUnfinishedFileIsHiddenAndRemovedOnceTheFolderLetsIt() {
        val ways = listOf(::failHalfway, ::stopWhileCreating)
        val refusals = listOf<() -> Exception>({ FileNotFoundException("offline") }, { IllegalStateException("not deleted") })
        for ((way, fail) in ways.withIndex()) for ((kind, how) in refusals.withIndex()) for (times in 1..4) for (restarts in listOf(false, true)) {
            val case = "way $way, refusal $kind, $times times, restarts $restarts"
            val cloud = cloud()
            cloud.create("other.nns")
            var folder = folder()
            refuses(cloud, times, how)
            fail(cloud, folder)
            assertTrue(case, "scope.nns" in cloud.server)
            for (round in 1..times) {
                if (restarts) folder = folder()
                clock += DocumentSyncFolder.TIDY_AGAIN_MS
                assertTrue(case, "scope.nns" in cloud.server)
                assertEquals(case, listOf("other.nns"), folder.list("").map { it.name })
            }
            assertEquals(case, setOf("other.nns"), cloud.server.keys)
            assertEquals(case, times + 1, tries)
            clock += DocumentSyncFolder.TIDY_AGAIN_MS
            assertEquals(case, listOf("other.nns"), folder.list("").map { it.name })
            assertEquals(case, times + 1, tries)
            assertFalse(case, File(device, "leftovers.json").exists())
        }
    }

    @Test
    fun aStoppedCreateKeepsWhatWasSavedBefore() {
        val cloud = cloud()
        saved().add(Leftovers.Entry(tree, "account/2", "account/50", "earlier.nns"))
        refuses(cloud, 1)
        stopWhileCreating(cloud, folder())
        assertEquals(listOf("earlier.nns"), saved().of(tree, "account/2").map { it.name })
        assertEquals(listOf("scope.nns"), saved().of(tree, UploadingFolder.ROOT).map { it.name })
    }

    @Test
    fun aFolderThatKeepsRefusingIsAskedOnceAMinute() {
        val cloud = cloud()
        val folder = folder()
        refuses(cloud, 100)
        failHalfway(cloud, folder)
        repeat(5) { folder.list("") }
        assertEquals(2, tries)
        clock += DocumentSyncFolder.TIDY_AGAIN_MS
        repeat(5) { folder.list("") }
        assertEquals(3, tries)
    }

    @Test
    fun aFileThatOnlySharesTheIdOrTheNameIsKept() {
        for (sameId in listOf(true, false)) {
            val cloud = cloud()
            refuses(cloud, 1)
            failHalfway(cloud, folder())
            val id = cloud.names.entries.first { it.value == "scope.nns" }.key
            if (sameId) {
                cloud.rename(id, "letter.txt")
            } else {
                cloud.delete(id)
                cloud.create("scope.nns")
            }
            val name = if (sameId) "letter.txt" else "scope.nns"
            repeat(3) {
                clock += DocumentSyncFolder.TIDY_AGAIN_MS
                assertEquals(listOf(name), folder().list("").map { it.name })
            }
            assertEquals(setOf(name), cloud.server.keys)
            assertEquals(1, tries)
        }
    }

    @Test
    fun theNameOfAnUnfinishedFileIsNotUsedAgainWhileItIsThere() {
        val cloud = cloud()
        val folder = folder()
        refuses(cloud, 2)
        failHalfway(cloud, folder)
        assertThrows(SyncFolderException.Exists::class.java) { folder.write("scope.nns", sealed) }
        folder.write("next.nns", sealed)
        cloud.finish()
        clock += DocumentSyncFolder.TIDY_AGAIN_MS
        folder.list("")
        folder.write("scope.nns", sealed)
        cloud.finish()
        repeat(3) {
            clock += DocumentSyncFolder.TIDY_AGAIN_MS
            assertEquals(listOf("next.nns", "scope.nns"), folder().list("").map { it.name }.sorted())
        }
        for (bytes in cloud.server.values) assertArrayEquals(sealed, bytes)
    }

    @Test
    fun aFileThatWasHandedOverIsNeverRemovedLater() {
        val cloud = cloud()
        val folder = folder()
        refuses(cloud, 0)
        cloud.reading = { throw FileNotFoundException("offline") }
        assertThrows(SyncFolderException.Unavailable::class.java) { folder.write("scope.nns", sealed) }
        cloud.finish()
        repeat(3) {
            clock += DocumentSyncFolder.TIDY_AGAIN_MS
            assertEquals(listOf("scope.nns"), folder().list("").map { it.name })
        }
        assertEquals(0, tries)
        assertArrayEquals(sealed, cloud.server["scope.nns"])
    }

    @Test
    fun leavingAFolderForgetsOnlyItsFiles() {
        cloud()
        val leftovers = saved()
        for (folder in listOf(tree, "content://other/tree/1")) for (n in 1..3) leftovers.add(Leftovers.Entry(folder, "parent/$n", "account/$n", "file-$n"))
        saved().forgetFolder(tree)
        for (n in 1..3) {
            assertTrue(saved().of(tree, "parent/$n").isEmpty())
            assertEquals(1, saved().of("content://other/tree/1", "parent/$n").size)
        }
        saved().forgetFolder("content://other/tree/1")
        assertFalse(File(device, "leftovers.json").exists())
    }

    @Test
    fun theSavedListStaysShortAndADamagedOneIsIgnored() {
        device.listFiles()?.forEach { it.deleteRecursively() }
        val leftovers = saved()
        for (n in 1..100) leftovers.add(Leftovers.Entry(tree, UploadingFolder.ROOT, "account/$n", "file-$n"))
        assertEquals((37..100).map { "file-$it" }, saved().of(tree, UploadingFolder.ROOT).map { it.name })
        File(device, "leftovers.json").writeText("{\"files\":[{\"tree\":1")
        assertTrue(saved().of(tree, UploadingFolder.ROOT).isEmpty())
    }

    companion object {
        const val NEXTCLOUD = "org.nextcloud.documents"
    }
}
