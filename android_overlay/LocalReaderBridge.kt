package ru.meshup.meshup_app

import android.app.Activity
import android.content.Intent
import android.provider.OpenableColumns
import android.util.AtomicFile
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import org.json.JSONObject

/** The reader has no external storage, persistent URI grant, or network API. */
internal class LocalReaderBridge(private val activity: MainActivity) {
    companion object {
        const val PICK = 4412
        private const val SHELF_LIMIT = 8 * 1024 * 1024
        private const val TOTAL_SHELF_LIMIT = 64L * 1024 * 1024
        private val serial = java.util.concurrent.Executors.newSingleThreadExecutor()
    }

    private var pending: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private val shelfRoot get() = File(activity.noBackupFilesDir, "local_reader_v1")

    private fun currentOwner(): String? {
        val raw = MainActivity.watchSession(activity) ?: return null
        val s = JSONObject(raw)
        if (s.optBoolean("isDemo")) return null
        val profile = s.optLong("profileId")
        val student = s.optLong("studentId")
        val guid = s.optString("personGuid")
        if (profile <= 0 || student <= 0 || guid.isEmpty() || s.optString("token").isBlank()) return null
        return MessageDigest.getInstance("SHA-256")
            .digest("$profile:$student:$guid".toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
    }

    fun register(engine: FlutterEngine) {
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "ru.meshup/local_reader")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> {
                    if (pending != null) {
                        result.error("busy", "Выбор файла уже открыт", null)
                        return@setMethodCallHandler
                    }
                    pending = result
                    try {
                        @Suppress("DEPRECATION")
                        activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, false)
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                                "text/plain", "application/epub+zip",
                                "application/x-fictionbook+xml", "application/xml",
                                "application/octet-stream"))
                        }, PICK)
                    } catch (_: Exception) {
                        pending = null
                        result.error("picker", "Не удалось открыть выбор файла", null)
                    }
                }
                "load", "save", "erase" -> {
                    val owner = call.argument<String>("owner")
                    val payload = call.argument<String>("payload")
                    serial.execute {
                        try {
                            val value: Any? = if (call.method == "erase") {
                                check(!shelfRoot.exists() || shelfRoot.deleteRecursively())
                                true
                            } else {
                                require(owner != null && owner.matches(Regex("[0-9a-f]{64}")) &&
                                    owner == currentOwner())
                                val file = File(shelfRoot, "$owner.json")
                                val atomic = AtomicFile(file)
                                if (call.method == "load") {
                                    try {
                                        atomic.openRead().use { ReaderArchive.bounded(it, SHELF_LIMIT).toString(Charsets.UTF_8) }
                                    } catch (_: java.io.FileNotFoundException) {
                                        null
                                    }
                                } else {
                                    require(payload != null && payload.length <= SHELF_LIMIT)
                                    val bytes = payload.toByteArray(Charsets.UTF_8)
                                    require(bytes.size <= SHELF_LIMIT)
                                    check(shelfRoot.isDirectory || shelfRoot.mkdirs())
                                    val others = shelfRoot.listFiles()?.filter { it.name != file.name }
                                        ?.sumOf { it.length() } ?: 0L
                                    require(others + bytes.size <= TOTAL_SHELF_LIMIT)
                                    val stream = atomic.startWrite()
                                    try {
                                        stream.write(bytes)
                                        atomic.finishWrite(stream)
                                    } catch (e: Exception) {
                                        atomic.failWrite(stream)
                                        throw e
                                    }
                                    check(atomic.openRead().use { ReaderArchive.bounded(it, SHELF_LIMIT).contentEquals(bytes) })
                                    true
                                }
                            }
                            activity.runOnUiThread { result.success(value) }
                        } catch (_: Exception) {
                            activity.runOnUiThread { result.error("storage", "Локальная полка недоступна", null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        pending?.success(null)
        pending = null
        channel?.setMethodCallHandler(null)
        channel = null
    }

    fun onActivityResult(resultCode: Int, data: Intent?) {
        val result = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        // Only a temporary picker capability. Never takePersistableUriPermission.
        if (uri.scheme != "content") {
            result.error("format", "Недоступный локальный файл", null)
            return
        }
        Thread {
            try {
                val resolver = activity.contentResolver
                val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
                    ?: throw IllegalArgumentException()
                require(name.length in 1..255 && name.none { it.code < 32 || it == '/' || it == '\\' })
                val type = name.substringAfterLast('.', "").lowercase(java.util.Locale.ROOT)
                require(type in setOf("txt", "fb2", "epub"))
                val bytes = resolver.openInputStream(uri)?.use { ReaderArchive.bounded(it, ReaderArchive.INPUT_LIMIT) }
                    ?: throw IllegalArgumentException()
                require(bytes.isNotEmpty())
                val value = if (type == "epub") mapOf("name" to name, "entries" to ReaderArchive.epub(bytes))
                    else mapOf("name" to name, "bytes" to bytes)
                activity.runOnUiThread { result.success(value) }
            } catch (_: Exception) {
                activity.runOnUiThread { result.error("format", "Формат повреждён или превышает ограничение", null) }
            }
        }.start()
    }
}
