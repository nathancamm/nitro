package com.ardia.android.film

import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.test.platform.app.InstrumentationRegistry
import com.ardia.android.sync.DocumentSyncFolder
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.Test

class Probe {
    private fun <T> op(name: String, block: () -> T): T? {
        val began = System.currentTimeMillis()
        return try {
            block().also { Log.i("Probe", "$name: ok in ${System.currentTimeMillis() - began} ms ${if (it is Collection<*>) "${it.size} entries" else ""}") }
        } catch (error: Throwable) {
            Log.i("Probe", "$name: FAILED after ${System.currentTimeMillis() - began} ms $error cause ${error.cause}")
            null
        }
    }

    @Test
    fun run() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val app = instrumentation.targetContext
        val intent = app.packageManager.getLaunchIntentForPackage(app.packageName)!!.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val activity = instrumentation.startActivitySync(intent) as ComponentActivity
        val picked = CountDownLatch(1)
        var tree: Uri? = null
        instrumentation.runOnMainSync {
            activity.activityResultRegistry.register("probe", ActivityResultContracts.OpenDocumentTree()) { tree = it; picked.countDown() }.launch(null)
        }
        Log.i("Probe", "picker open")
        check(picked.await(240, TimeUnit.SECONDS)) { "no folder picked" }
        val uri = checkNotNull(tree) { "picker cancelled" }
        val resolver = app.contentResolver
        Log.i("Probe", "picked $uri")
        op("take permission") { resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION) }
        Log.i("Probe", "persisted ${DocumentSyncFolder.hasPersistedAccess(resolver, uri.toString())}")
        val place = op("locate") { DocumentSyncFolder.locate(resolver, uri.toString()) } ?: return
        Log.i("Probe", "place $place")
        val folder = DocumentSyncFolder(resolver, place)
        op("list root") { folder.list("") }
        val chain = "m".repeat(26)
        op("list chain") { folder.list(chain) }
        val mine = "$chain/${"z".repeat(26)}"
        op("create scope") { folder.createDirectory(mine) }
        op("write good") { folder.write("$mine/good.nns", ByteArray(3000) { 1 }) }
        val dc = android.provider.DocumentsContract::class.java
        fun child(of: String, name: String): String? = resolver.query(android.provider.DocumentsContract.buildChildDocumentsUriUsingTree(uri, of), arrayOf("document_id", "_display_name"), null, null)!!.use { c -> var id: String? = null; while (c.moveToNext()) if (c.getString(1) == name) id = c.getString(0); id }
        val scopeId = child(child(android.provider.DocumentsContract.getTreeDocumentId(uri), chain)!!, "z".repeat(26))!!
        val saved = java.io.File(app.noBackupFilesDir, "lab-leftovers.json")
        fun fresh() = DocumentSyncFolder(resolver, place, leftovers = com.ardia.android.sync.Leftovers(saved))
        fun network(on: Boolean) { instrumentation.uiAutomation.executeShellCommand("cmd connectivity airplane-mode ${if (on) "disable" else "enable"}").close(); Thread.sleep(if (on) 15_000 else 6_000) }
        val made = op("unfinished file") { android.provider.DocumentsContract.createDocument(resolver, android.provider.DocumentsContract.buildDocumentUriUsingTree(uri, scopeId), "application/octet-stream", "unfinished.nns")!!.also { val out = resolver.openFileDescriptor(it, "wt")!!; java.io.FileOutputStream(out.fileDescriptor).write(ByteArray(900)); out.closeWithError("unfinished") } }!!
        network(false)
        val discard = DocumentSyncFolder::class.java.getDeclaredMethod("discard", String::class.java, String::class.java, String::class.java).apply { isAccessible = true }
        val offline = fresh()
        op("removal while offline") { discard.invoke(offline, scopeId, android.provider.DocumentsContract.getDocumentId(made), "unfinished.nns") }
        Log.i("Probe", "remembered ${saved.takeIf { it.exists() }?.readText()}")
        op("list while offline") { offline.list(mine) }?.forEach { Log.i("Probe", "offline shows $it") }
        network(true)
        Thread.sleep(62_000)
        val later = fresh()
        op("list after a restart, online") { later.list(mine) }?.forEach { Log.i("Probe", "online shows $it") }
        op("write next") { later.write("$mine/next.nns", ByteArray(4000) { 2 }) }
        Thread.sleep(8_000)
        op("list again") { fresh().list(mine) }?.forEach { Log.i("Probe", "again shows $it") }
        Log.i("Probe", "remembered at the end ${if (saved.exists()) saved.readText() else "no file"}")
        Log.i("Probe", "done")
    }
}
