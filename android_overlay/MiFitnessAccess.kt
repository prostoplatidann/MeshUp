package ru.meshup.meshup_app

import android.content.ComponentName
import android.content.Context
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.IBinder
import rikka.shizuku.Shizuku

/**
 * Reads the Mi Fitness folder through Shizuku (shell/ADB identity). A regular app cannot
 * open /sdcard/Android/data/com.xiaomi.wearable, so the work happens in a Shizuku user
 * service and only a small text window around the auth key comes back.
 */
object MiFitnessAccess {
    private const val PKG = "com.xiaomi.wearable"
    private const val CONTEXT_RADIUS = 4096

    private val CANDIDATES = listOf(
        "/sdcard/Android/data/$PKG/files/log/XiaomiFit.main.log.bak.1",
        "/sdcard/Android/data/$PKG/files/log/XiaomiFit.main.log",
        "/sdcard/Android/data/$PKG/files/log/XiaomiFit.device.log",
        "/sdcard/Android/data/$PKG/files/persist_log1.log",
    )

    @Volatile
    private var shell: IMeshupShell? = null

    @Volatile
    private var binding = false

    fun binderAlive(): Boolean = runCatching { Shizuku.pingBinder() }.getOrDefault(false)

    fun granted(): Boolean = runCatching {
        binderAlive() && Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
    }.getOrDefault(false)

    fun requestPermission(code: Int) {
        runCatching { if (binderAlive()) Shizuku.requestPermission(code) }
    }

    fun connect(context: Context, onReady: (Boolean) -> Unit) {
        if (shell != null) {
            onReady(true)
            return
        }
        if (!granted() || binding) {
            onReady(false)
            return
        }
        binding = true
        val app = context.applicationContext
        val args = Shizuku.UserServiceArgs(
            ComponentName(app.packageName, ShizukuShellService::class.java.name)
        ).daemon(false).processNameSuffix("shell").debuggable(false).version(1)
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
                shell = IMeshupShell.Stub.asInterface(service)
                binding = false
                onReady(shell != null)
            }

            override fun onServiceDisconnected(name: ComponentName?) {
                shell = null
                binding = false
            }
        }
        runCatching { Shizuku.bindUserService(args, connection) }
            .onFailure {
                binding = false
                onReady(false)
            }
    }

    /** (file name, text window that contains the auth key) for every Mi Fitness file that has one. */
    fun readKeyContexts(): List<Pair<String, String>> {
        val api = shell ?: return emptyList()
        val out = ArrayList<Pair<String, String>>()
        for (path in CANDIDATES) {
            val text = runCatching { api.authKeyContext(path, CONTEXT_RADIUS) }.getOrNull()
            if (text.isNullOrEmpty()) continue
            out.add(path.substringAfterLast('/') to text)
        }
        return out
    }
}