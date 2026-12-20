package ru.meshup.meshup_app

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import androidx.core.content.FileProvider
import com.google.archivepatcher.applier.FileByFileV1DeltaApplier
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FilterOutputStream
import java.io.IOException
import java.io.OutputStream
import java.security.MessageDigest
import java.util.zip.GZIPInputStream
import kotlin.concurrent.thread

class UpdateFileProvider : FileProvider()

class ApkUpdater(private val activity: Activity) {
    private val manager get() = activity.packageManager
    private val memoryManager get() = activity.getSystemService(ActivityManager::class.java)
    private val updates get() = File(activity.cacheDir, "updates")
    private val timing get() = activity.getSharedPreferences("apk_delta", Activity.MODE_PRIVATE)
    private val baseApk by lazy {
        val installed = activity.applicationInfo
        if (!installed.splitSourceDirs.isNullOrEmpty()) null
        else File(installed.sourceDir).takeIf { it.isFile && it.length() in 1..WORK_BYTES }
    }
    private val baseSha by lazy { baseApk?.let(::sha256) }

    private companion object {
        const val WORK_BYTES = 64L * 1024 * 1024
        const val SPACE_MARGIN = 16L * 1024 * 1024
        const val MAX_APK = 300L * 1024 * 1024
        const val MAX_PATCH = 32L * 1024 * 1024
        val HASH_FORMAT = Regex("[a-f0-9]{64}")
        val deltaLock = Any()
    }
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
                    "deltaInfo" -> thread(name = "inspect-apk-delta") {
                        val info = runCatching { deltaInfo() }.getOrNull()
                        activity.runOnUiThread { result.success(info) }
                    }
                    "applyDelta" -> thread(name = "apply-apk-delta") {
                        val applied = runCatching {
                            val oldSha = requireNotNull(call.argument<String>("oldSha"))
                            val targetSha = requireNotNull(call.argument<String>("sha"))
                            val patchSha = requireNotNull(call.argument<String>("patchSha"))
                            val size = requireNotNull(call.argument<Number>("size")).toLong()
                            val patchSize = requireNotNull(call.argument<Number>("patchSize")).toLong()
                            applyDelta(oldSha, targetSha, patchSha, size, patchSize)
                        }.isSuccess
                        activity.runOnUiThread { result.success(applied) }
                    }
                    "verify", "install" -> {
                        val hash = requireNotNull(call.argument<String>("sha"))
                        require(HASH_FORMAT.matches(hash))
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

    private fun lowMemory(): Boolean {
        val manager = memoryManager ?: return true
        val memory = ActivityManager.MemoryInfo()
        manager.getMemoryInfo(memory)
        return manager.isLowRamDevice || memory.lowMemory
    }

    private fun deltaInfo(): Map<String, Any>? {
        val sha = baseSha ?: return null
        val connectivity = activity.getSystemService(ConnectivityManager::class.java)
        // activeNetwork and the class-based service lookup are available on minSdk 24.
        val network = runCatching {
            connectivity?.let { it.getNetworkCapabilities(it.activeNetwork) }
        }.getOrNull()
        val transport = when {
            network?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true -> "wifi"
            network?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true -> "cellular"
            network?.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) == true -> "ethernet"
            else -> "other"
        }
        return buildMap {
            put("sha", sha)
            put("freeBytes", activity.cacheDir.usableSpace)
            put("lowMemory", lowMemory())
            put("networkKbps", network?.linkDownstreamBandwidthKbps ?: 0)
            put("transport", transport)
            val applyMs = timing.getLong("applyMs", 0L)
            if (applyMs > 0) put("applyMs", applyMs)
        }
    }

    private fun applyDelta(
        oldSha: String,
        targetSha: String,
        patchSha: String,
        size: Long,
        patchSize: Long,
    ) = synchronized(deltaLock) {
        require(listOf(oldSha, targetSha, patchSha).all(HASH_FORMAT::matches))
        require(size in 1..MAX_APK && patchSize in 1..MAX_PATCH)
        val old = requireNotNull(baseApk)
        check(baseSha == oldSha && !lowMemory())
        check(activity.cacheDir.usableSpace >= size + WORK_BYTES + SPACE_MARGIN)
        val patch = File(updates, "$patchSha.patch.gz")
        val target = File(updates, "$targetSha.apk")
        try {
            check(patch.length() == patchSize && sha256(patch) == patchSha)
            val result = File.createTempFile("delta-", ".apk", updates)
            try {
                val started = SystemClock.elapsedRealtime()
                GZIPInputStream(patch.inputStream().buffered()).use { uncompressed ->
                    LimitedOutput(result.outputStream().buffered(), size).use { output ->
                        FileByFileV1DeltaApplier(updates).applyDelta(old, uncompressed, output)
                    }
                }
                check(result.length() == size && verify(result, targetSha))
                check(result.renameTo(target))
                timing.edit().putLong("applyMs",
                    (SystemClock.elapsedRealtime() - started).coerceAtLeast(1)).apply()
            } finally {
                result.delete()
            }
        } finally {
            patch.delete()
        }
    }

    private class LimitedOutput(output: OutputStream, private var remaining: Long) :
        FilterOutputStream(output) {
        override fun write(value: Int) {
            if (remaining <= 0) throw IOException("APK output exceeds expected size")
            out.write(value)
            remaining--
        }

        override fun write(bytes: ByteArray, offset: Int, length: Int) {
            if (length > remaining) throw IOException("APK output exceeds expected size")
            out.write(bytes, offset, length)
            remaining -= length
        }
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val bytes = ByteArray(65536)
            while (true) {
                val n = input.read(bytes)
                if (n < 0) break
                digest.update(bytes, 0, n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    @Suppress("DEPRECATION")
    private fun verify(file: File, hash: String): Boolean {
        if (sha256(file) != hash) return false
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
