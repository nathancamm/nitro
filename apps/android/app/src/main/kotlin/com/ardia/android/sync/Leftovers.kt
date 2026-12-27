package com.ardia.android.sync

import java.io.File
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

class Leftovers(private val file: File?) {
    data class Entry(val tree: String, val parent: String, val id: String, val name: String)

    private val entries: LinkedHashSet<Entry> by lazy { read() }

    @Synchronized
    fun of(tree: String, parent: String): List<Entry> = entries.filter { it.tree == tree && it.parent == parent }

    @Synchronized
    fun add(entry: Entry) {
        if (!entries.add(entry)) return
        while (entries.size > MOST) entries.remove(entries.first())
        save()
    }

    @Synchronized
    fun forget(gone: Collection<Entry>) {
        if (entries.removeAll(gone.toSet())) save()
    }

    @Synchronized
    fun forgetFolder(tree: String) = forget(entries.filter { it.tree == tree })

    private fun save() {
        val target = file ?: return
        if (entries.isEmpty()) {
            DurableFile.remove(target)
            return
        }
        val array = JSONArray()
        for (entry in entries) array.put(JSONObject().put("tree", entry.tree).put("parent", entry.parent).put("id", entry.id).put("name", entry.name))
        DurableFile.write(target, JSONObject().put("v", 1).put("files", array).toString().toByteArray(Charsets.UTF_8))
    }

    private fun read(): LinkedHashSet<Entry> {
        val found = LinkedHashSet<Entry>()
        val bytes = file?.let { DurableFile.read(it, LARGEST).bytes } ?: return found
        try {
            val array = JSONObject(String(bytes, Charsets.UTF_8)).getJSONArray("files")
            for (at in 0 until minOf(array.length(), MOST)) {
                val entry = array.getJSONObject(at)
                found += Entry(entry.getString("tree"), entry.getString("parent"), entry.getString("id"), entry.getString("name"))
            }
        } catch (damaged: JSONException) {
            found.clear()
        }
        return found
    }

    companion object {
        const val MOST = 64
        private const val LARGEST = 1024 * 1024
    }
}
