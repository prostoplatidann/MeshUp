package ru.meshup.meshup_app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodChannel

/** A one-shot Storage Access Framework grant; never read/copy documents to a
 * cache, request storage permission, or treat a picker result as a submission. */
internal class AnswerDocuments(private val activity: Activity) {
    companion object { const val REQUEST = 4412 }
    private var pending: MethodChannel.Result? = null

    fun open(multiple: Boolean, types: List<String>, result: MethodChannel.Result) {
        if (pending != null) { result.success(emptyList<String>()); return }
        val mime = types.flatMap { it.split(',') }.map { it.trim() }
            .filter { it.matches(Regex("[a-zA-Z0-9.+*-]+/[a-zA-Z0-9.+*-]+")) }.distinct()
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime.singleOrNull() ?: "*/*"
            if (mime.size > 1) putExtra(Intent.EXTRA_MIME_TYPES, mime.toTypedArray())
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
        }
        pending = result
        try { activity.startActivityForResult(intent, REQUEST) }
        catch (_: Exception) { pending = null; result.error("NO_PICKER", "No document picker", null) }
    }

    fun finish(code: Int, data: Intent?) {
        val result = pending ?: return
        pending = null
        val selected = mutableSetOf<Uri>()
        if (code == Activity.RESULT_OK && data != null) {
            data.data?.let { selected.add(it) }
            data.clipData?.let { clip ->
                for (i in 0 until minOf(clip.itemCount, 32)) clip.getItemAt(i).uri?.let { selected.add(it) }
            }
        }
        result.success(selected.filter { it.scheme == "content" && !it.authority.isNullOrEmpty() &&
            it.authority?.startsWith(activity.packageName) == false }.map { it.toString() })
    }
}
