package ru.meshup.meshup_app

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

class UpdateFileProvider : FileProvider()

class ApkUpdater(private val activity: Activity) {
    private val manager get() = activity.packageManager
    private fun permitted() = Build.VERSION.SDK_INT < 26 || manager.canRequestPackageInstalls()

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "meshup/apk").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "permitted" -> result.success(permitted())
                    "permission" -> {
                        if (!permitted()) activity.startActivity(Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}")
                        ))
                        result.success(null)
                    }
                    "verify", "install" -> {
                        val hash = requireNotNull(call.argument<String>("sha"))
                        require(hash.matches(Regex("[a-f0-9]{64}")))
                        val file = File(activity.cacheDir, "updates/$hash.apk")
                        thread(name = "verify-update") {
                            val valid = runCatching { verify(file, hash) }.getOrDefault(false)
                            activity.runOnUiThread {
                                if (!valid) {
                                    NativeDiagnostics.record(NativeDiagnostic.APK_INVALID)
                                    file.delete()
                                    result.error("invalid", "Не совпала сумма, версия, пакет или подпись APK.", null)
                                } else if (call.method == "verify") {
                                    NativeDiagnostics.record(NativeDiagnostic.APK_VERIFIED)
                                    result.success(null)
                                } else try {
                                    check(!activity.isFinishing && !activity.isDestroyed && permitted())
                                    val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
                                    activity.startActivity(Intent(Intent.ACTION_VIEW)
                                        .setDataAndType(uri, "application/vnd.android.package-archive")
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                    NativeDiagnostics.record(NativeDiagnostic.APK_INSTALLER_OPEN)
                                    result.success(null)
                                } catch (_: Exception) {
                                    NativeDiagnostics.record(NativeDiagnostic.APK_INSTALLER_ERROR)
                                    result.error("installer", "Не удалось открыть установщик Android. Проверь разрешение.", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("permission", "Проверь разрешение на установку приложений в настройках Android.", null)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun verify(file: File, hash: String): Boolean {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val bytes = ByteArray(65536)
            while (true) {
                val n = input.read(bytes)
                if (n < 0) break
                digest.update(bytes, 0, n)
            }
        }
        if (digest.digest().joinToString("") { "%02x".format(it) } != hash) return false
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val apk = manager.getPackageArchiveInfo(file.absolutePath, flags) ?: return false
        val current = manager.getPackageInfo(activity.packageName, flags)
        fun PackageInfo.signers() = if (Build.VERSION.SDK_INT >= 28)
            signingInfo?.apkContentsSigners?.toSet().orEmpty() else signatures?.toSet().orEmpty()
        fun PackageInfo.code() = if (Build.VERSION.SDK_INT >= 28) longVersionCode else versionCode.toLong()
        return apk.packageName == activity.packageName && apk.code() > current.code() &&
            current.signers().isNotEmpty() && apk.signers() == current.signers()
    }
}
