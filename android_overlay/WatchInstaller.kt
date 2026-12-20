package ru.meshup.meshup_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.zip.ZipFile
import kotlin.concurrent.thread
import org.json.JSONObject

class WatchInstaller(private val activity: Activity) {
    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "meshup/watch-install").setMethodCallHandler { call, result ->
            if (call.method == "manage") {
                try {
                    val intent = Intent(activity, BandSerialActivity::class.java)
                    call.argument<String>("schedule")?.let {
                        require(it.toByteArray().size <= 64000)
                        intent.putExtra("schedule", it)
                    }
                    activity.startActivity(intent)
                    result.success(null)
                } catch (_: Exception) {
                    result.error("failed", "Installation manager unavailable", null)
                }
                return@setMethodCallHandler
            }
            if (call.method != "install") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val direct = call.argument<Boolean>("direct") == true
            NativeDiagnostics.record(NativeDiagnostic.WATCH_RPK_PREPARE)
            thread(name = "prepare-watch-package") {
                val uri = runCatching {
                    val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
                    require(bytes.size in 100..4194304)
                    val sha = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
                    require(sha == call.argument<String>("hash"))
                    val dir = File(activity.cacheDir, "watch").apply { mkdirs() }
                    val file = File(dir, "$sha.rpk")
                    file.writeBytes(bytes)
                    ZipFile(file).use { zip ->
                        val entry = requireNotNull(zip.getEntry("manifest.json"))
                        require(entry.size in 1L..65536L)
                        val json = JSONObject(zip.getInputStream(entry).bufferedReader().use { it.readText() })
                        require(json.getString("package") == "ru.meshup.meshup_app")
                        require(json.getString("versionName") == call.argument<String>("version"))
                        require(json.getInt("versionCode") == call.argument<Int>("code"))
                    }
                    FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
                }.getOrNull()
                activity.runOnUiThread {
                    if (uri == null) {
                        NativeDiagnostics.record(NativeDiagnostic.WATCH_RPK_INVALID)
                        result.error("invalid", "Invalid RPK", null)
                    } else try {
                        if (direct) {
                            activity.startActivity(Intent(activity, BandSerialActivity::class.java)
                                .putExtra("sha", call.argument<String>("hash")))
                            NativeDiagnostics.record(NativeDiagnostic.WATCH_RPK_INSTALLER_OPEN)
                            result.success(null)
                            return@runOnUiThread
                        }
                        val intent = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/octet-stream")
                            .setPackage("nodomain.freeyourgadget.gadgetbridge")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        activity.startActivity(intent)
                        NativeDiagnostics.record(NativeDiagnostic.WATCH_RPK_INSTALLER_OPEN)
                        result.success(null)
                    } catch (_: ActivityNotFoundException) {
                        NativeDiagnostics.record(NativeDiagnostic.WATCH_RPK_INSTALLER_ERROR)
                        result.error("missing", "Gadgetbridge unavailable", null)
                    } catch (_: Exception) {
                        NativeDiagnostics.record(NativeDiagnostic.WATCH_RPK_INSTALLER_ERROR)
                        result.error("failed", "Installation failed", null)
                    }
                }
            }
        }
    }
}
