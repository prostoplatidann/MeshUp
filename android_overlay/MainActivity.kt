package ru.meshup.meshup_app

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "ru.meshup/native"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCookies" -> {
                    val urls = call.argument<List<String>>("urls") ?: listOf(
                        "https://school.mos.ru/",
                        "https://school.mos.ru/diary/",
                        "https://school.mos.ru/api/",
                        "https://dnevnik.mos.ru/",
                        "https://uchebnik.mos.ru/",
                        "https://mos.ru/",
                        "https://login.mos.ru/"
                    )
                    try {
                        val cm = CookieManager.getInstance()
                        cm.setAcceptCookie(true)
                        cm.flush()
                        val map = HashMap<String, String>()
                        for (u in urls) {
                            val raw = cm.getCookie(u)
                            if (!raw.isNullOrBlank()) {
                                map[u] = raw
                            }
                        }
                        result.success(map)
                    } catch (e: Exception) {
                        result.error("COOKIE_ERR", e.message, null)
                    }
                }

                "setCookies" -> {
                    val token = call.argument<String>("token") ?: ""
                    val cookieHeader = call.argument<String>("cookieHeader") ?: ""
                    try {
                        val cm = CookieManager.getInstance()
                        cm.setAcceptCookie(true)
                        if (token.isNotBlank()) {
                            for (host in listOf("https://school.mos.ru", "https://dnevnik.mos.ru", "https://uchebnik.mos.ru")) {
                                cm.setCookie(host, "aupd_token=$token; Path=/; Secure")
                            }
                        }
                        if (cookieHeader.isNotBlank()) {
                            for (pair in cookieHeader.split(";")) {
                                val trimmed = pair.trim()
                                if (trimmed.contains("=")) {
                                    cm.setCookie("https://school.mos.ru", "$trimmed; Path=/; Secure")
                                }
                            }
                        }
                        cm.flush()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("COOKIE_SET_ERR", e.message, null)
                    }
                }

                "clearCookies" -> {
                    try {
                        val cm = CookieManager.getInstance()
                        cm.removeAllCookies { _ ->
                            cm.flush()
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.error("COOKIE_CLEAR_ERR", e.message, null)
                    }
                }

                "saveDownload" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val fileName = call.argument<String>("fileName") ?: "download.bin"
                    val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                    val openAfter = call.argument<Boolean>("openAfter") ?: false
                    if (bytes == null) {
                        result.error("BAD_ARGS", "bytes is null", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val resMap = saveBytesToDownloads(bytes, fileName, mimeType, openAfter)
                        result.success(resMap)
                    } catch (e: Exception) {
                        result.error("DOWNLOAD_SAVE_ERR", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun saveBytesToDownloads(
        bytes: ByteArray,
        fileName: String,
        mimeType: String,
        openAfter: Boolean
    ): Map<String, Any?> {
        val out = HashMap<String, Any?>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/МЭШап")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
            val uri: Uri = resolver.insert(collection, values)
                ?: throw IllegalStateException("MediaStore insert returned null")

            resolver.openOutputStream(uri)?.use { stream ->
                stream.write(bytes)
                stream.flush()
            } ?: throw IllegalStateException("Unable to open MediaStore output stream")

            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)

            out["uri"] = uri.toString()
            out["displayPath"] = "Загрузки/МЭШап/$fileName"
            out["opened"] = false

            if (openAfter) {
                try {
                    val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, mimeType)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(viewIntent)
                    out["opened"] = true
                } catch (_: Exception) {
                    out["opened"] = false
                }
            }
            return out
        } else {
            val dir = File(cacheDir, "meshup_downloads")
            if (!dir.exists()) dir.mkdirs()
            val file = File(dir, fileName)
            FileOutputStream(file).use { it.write(bytes) }
            out["localPath"] = file.absolutePath
            out["displayPath"] = file.absolutePath
            out["opened"] = false
            return out
        }
    }
}
