package ru.meshup.meshup_app

import android.app.Activity
import android.content.Intent
import android.content.ClipData
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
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
        private val previewEpoch = java.util.concurrent.atomic.AtomicLong()
        private val activePreviewUri = java.util.concurrent.atomic.AtomicReference<Uri?>()
        private const val PREVIEW_TTL_MS = 120_000L
    }

    private var pending: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private val shelfRoot get() = File(activity.noBackupFilesDir, "local_reader_v1")
    private val previewRoot get() = File(activity.cacheDir, "meshup_reader_preview")
    private val handler = Handler(Looper.getMainLooper())

    private fun ownerOf(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        val s=JSONObject(raw)
        if(s.optBoolean("isDemo")) return "demo"
        val profile=s.optLong("profileId")
        val student=s.optLong("studentId")
        val guid=s.optString("personGuid")
        if(profile<=0 || student<=0 || guid.isEmpty() || s.optString("token").isBlank()) return null
        return MessageDigest.getInstance("SHA-256")
            .digest("$profile:$student:$guid".toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
    }

    private fun attachmentOwner(): String? = ownerOf(MainActivity.watchSession(activity))

    private fun previewUri(file:File):Uri = FileProvider.getUriForFile(
        activity, "${activity.packageName}.updates", file)

    // Serialized I/O, but cancellation epoch changes immediately on the UI
    // thread, so a pending write cannot launch a viewer after lock/sign-out.
    private fun clearPreview() {
        if (!previewRoot.exists()) return
        var revoked=true
        previewRoot.walkBottomUp().filter { it.isFile }.forEach {
            if(runCatching { activity.revokeUriPermission(previewUri(it), Intent.FLAG_GRANT_READ_URI_PERMISSION) }.isFailure)
                revoked=false
        }
        val deleted=previewRoot.deleteRecursively()
        check(revoked && deleted)
    }

    private fun invalidatePreviewGrant():Long {
        val epoch=previewEpoch.incrementAndGet()
        activePreviewUri.getAndSet(null)?.let { uri ->
            // Revocation is immediate; serialized deletion also retries all
            // existing URIs, including interrupted/process-restored copies.
            runCatching { activity.revokeUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) }
        }
        return epoch
    }

    fun revokeAttachmentAccess() {
        invalidatePreviewGrant()
        serial.execute { runCatching { clearPreview() } }
    }

    fun onSessionChanging(next: String?) {
        val changed=runCatching { attachmentOwner()!=ownerOf(next) }.getOrDefault(true)
        if(changed) revokeAttachmentAccess()
    }

    private fun attachmentLimit(name:String):Int {
        require(name.length in 1..255 && name.none { it.code < 32 || it.code == 127 ||
            it == '/' || it == '\\' || it == ':' })
        return when(name.substringAfterLast('.', "").lowercase(java.util.Locale.ROOT)) {
            "txt","fb2" -> 2*1024*1024
            "epub" -> ReaderArchive.INPUT_LIMIT
            else -> throw IllegalArgumentException()
        }
    }

    private fun openAttachmentExternal(owner:String?,name:String?,bytes:ByteArray?,ttlMs:Int?,
        result:MethodChannel.Result,demoFormat:String?=null) {
        val ticket=invalidatePreviewGrant()
        val demo=demoFormat!=null
        fun allowed()=if(demo) MainActivity.readerDemoVaultEmpty(activity)
            else owner!=null && owner!="demo" && owner==attachmentOwner()
        serial.execute {
            try {
                require(allowed())
                // Demo chooser accepts only these built-in neutral samples.
                // Neither a caller-supplied filename nor bytes reach the URI.
                val safeName=if(demo) when(demoFormat) {
                    "txt" -> "demo.txt"
                    "fb2" -> "demo.fb2"
                    else -> throw IllegalArgumentException()
                } else when(name) {
                    "document.txt" -> "document.txt"
                    "document.epub" -> "document.epub"
                    "document.fb2" -> "document.fb2"
                    else -> throw IllegalArgumentException()
                }
                val safeBytes=if(demo) when(demoFormat) {
                    "txt" -> "Демонстрационный текст МЭШапа.".toByteArray(Charsets.UTF_8)
                    "fb2" -> "<FictionBook><body><section><title><p>Демо</p></title><p>Демонстрационный текст МЭШапа.</p></section></body></FictionBook>".toByteArray(Charsets.UTF_8)
                    else -> throw IllegalArgumentException()
                } else bytes ?: throw IllegalArgumentException()
                require(safeBytes.isNotEmpty() && safeBytes.size<=attachmentLimit(safeName))
                clearPreview()
                check(ticket==previewEpoch.get())
                val dir=File(previewRoot,java.util.UUID.randomUUID().toString())
                check(dir.mkdirs())
                val file=File(dir,safeName)
                file.outputStream().use { it.write(safeBytes) }
                val uri=previewUri(file)
                val mime=when(safeName.substringAfterLast('.').lowercase(java.util.Locale.ROOT)) {
                    "txt" -> "text/plain"
                    "epub" -> "application/epub+zip"
                    else -> "application/x-fictionbook+xml"
                }
                activity.runOnUiThread {
                    try {
                        check(ticket==previewEpoch.get() && allowed() &&
                            activity.hasWindowFocus() && !activity.isFinishing && !activity.isDestroyed)
                        val target=Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri,mime)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            clipData=ClipData.newRawUri("reader attachment",uri)
                        }
                        val chooser=Intent.createChooser(target,"Открыть файл в приложении").apply {
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        activePreviewUri.set(uri)
                        activity.startActivity(chooser)
                        handler.postDelayed({
                            if(previewEpoch.get()==ticket) revokeAttachmentAccess()
                        },(ttlMs?.toLong() ?: PREVIEW_TTL_MS).coerceIn(1000L,PREVIEW_TTL_MS))
                        result.success(true)
                    } catch(_:Exception) {
                        if(previewEpoch.get()==ticket) revokeAttachmentAccess()
                        result.success(false)
                    }
                }
            } catch(_:Exception) {
                if(previewEpoch.get()==ticket) runCatching { clearPreview() }
                activity.runOnUiThread { result.success(false) }
            }
        }
    }

    fun supportsOwner(owner:String):Boolean=runCatching {
        if(owner=="demo") MainActivity.readerDemoVaultEmpty(activity) else currentOwner()==owner
    }.getOrDefault(false)
    fun oldOwner():String?=runCatching{currentOwner()}.getOrNull()
    fun isNewOwner(next:String?):Boolean=runCatching{attachmentOwner()!=ownerOf(next)}.getOrDefault(true)
    private fun currentOwner(): String? = attachmentOwner()?.takeUnless { it=="demo" }

    fun register(engine: FlutterEngine) {
        revokeAttachmentAccess() // clean interrupted previous process previews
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
                "readAttachmentPin", "decodeAttachmentEpub" -> {
                    val owner=call.argument<String>("owner")
                    val name=call.argument<String>("name")
                    val id=call.argument<String>("id")
                    val bytes=call.argument<ByteArray>("bytes")
                    val limit=call.argument<Int>("limit")
                    val ticket=previewEpoch.get()
                    serial.execute {
                        try {
                            require(owner!=null && owner!="demo" && owner==attachmentOwner() && ticket==previewEpoch.get())
                            val value:Any?=if(call.method=="readAttachmentPin") {
                                require(owner!="demo" && limit!=null && limit in setOf(2*1024*1024, ReaderArchive.INPUT_LIMIT))
                                require(id!=null && id.isNotEmpty() && id.length<=160)
                                val file=PrivatePinCache(activity.cacheDir).file("reader:$owner:$id")
                                if(!file.isFile) null else file.inputStream().use {
                                    ReaderArchive.bounded(it,limit)
                                }
                            } else {
                                require(name!=null && name.endsWith(".epub",true) && bytes!=null &&
                                    bytes.isNotEmpty() && bytes.size<=attachmentLimit(name))
                                mapOf("name" to name,"entries" to ReaderArchive.epub(bytes))
                            }
                            activity.runOnUiThread {
                                if(ticket==previewEpoch.get() && runCatching { owner==attachmentOwner() }.getOrDefault(false))
                                    result.success(value)
                                else result.error("attachment","Материал недоступен",null)
                            }
                        } catch(_:Exception) {
                            activity.runOnUiThread { result.error("attachment","Материал недоступен или превышает ограничение",null) }
                        }
                    }
                }
                "openAttachmentExternal" -> openAttachmentExternal(call.argument("owner"),call.argument("name"),
                    call.argument("bytes"),call.argument("ttlMs"),result)
                "openDemoAttachmentExternal" -> {
                    val format=call.argument<String>("format")
                    if(format !in setOf("txt","fb2")) result.success(false)
                    else openAttachmentExternal(null,null,null,call.argument("ttlMs"),result,format)
                }
                "revokeAttachmentAccess" -> {
                    revokeAttachmentAccess()
                    result.success(true)
                }
                "load", "save", "erase" -> {
                    val owner = call.argument<String>("owner")
                    val payload = call.argument<String>("payload")
                    if(call.method=="erase") invalidatePreviewGrant()
                    serial.execute {
                        try {
                            val value: Any? = if (call.method == "erase") {
                                clearPreview()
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
        revokeAttachmentAccess()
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
