package ru.meshup.meshup_app

import android.annotation.SuppressLint
import android.app.Activity
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.security.MessageDigest

/** Periodic jobs run in the app process, without launching an Activity.
 * Job extras never contain a token, Bluetooth address, key or calendar.
 */
class WatchAutoJob : JobService() {
    companion object {
        private const val ID = 51028
        private val intervals = setOf(15, 30, 60, 120, 240, 480, 720, 1440)
        private var active: WatchAutoJob? = null
        private var manual = 0

        private fun prefs(c: Context) = c.getSharedPreferences("meshup_watch_auto", Context.MODE_PRIVATE)
        private fun scheduler(c: Context) = c.getSystemService(JobScheduler::class.java)
        private fun digest(value: String) = MessageDigest.getInstance("SHA-256")
            .digest(value.toByteArray()).joinToString("") { "%02x".format(it) }

        private fun owner(raw: String?): String? = runCatching {
            val obj = JSONObject(requireNotNull(raw))
            val student = obj.optLong("studentId")
            val guid = obj.optString("personGuid")
            require(student > 0 && guid.isNotBlank() && !obj.optBoolean("isDemo"))
            require(obj.optString("token").isNotBlank() && obj.optBoolean("diaryCookiesOnly"))
            digest("${obj.optLong("profileId")}:$student:$guid")
        }.getOrNull()

        private fun read(c: Context) = runCatching { MainActivity.watchSession(c) }.getOrNull()

        @SuppressLint("MissingPermission")
        private fun device(c: Context): BluetoothDevice? = runCatching {
            val adapter = requireNotNull(c.getSystemService(BluetoothManager::class.java).adapter)
            require(adapter.isEnabled)
            val band = Regex("""(?i)\b(?:smart|mi)\s*band\s*10\b(?!\s*(?:Pro|Active))""")
            adapter.bondedDevices.filter {
                band.containsMatchIn(it.name.orEmpty()) && BandPairingVault(c, it.address).hasSaved()
            }.singleOrNull()
        }.getOrNull()

        fun manualOpened() {
            manual++
            active?.finish("error")
        }

        fun manualClosed() { manual = (manual - 1).coerceAtLeast(0) }

        fun disable(c: Context) {
            active?.finish("error")
            prefs(c).edit().clear().apply()
            runCatching { scheduler(c).cancel(ID) }
        }

        fun accountChanged(c: Context, raw: String) {
            val previous = prefs(c).getString("owner", null) ?: return
            if (owner(raw) != previous) disable(c)
        }

        private fun configure(c: Context, minutes: Int) {
            require(minutes == 0 || minutes in intervals)
            disable(c)
            if (minutes == 0) return
            val target = device(c) ?: return
            val profile = owner(read(c)) ?: return
            val job = JobInfo.Builder(ID, ComponentName(c, WatchAutoJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPeriodic(minutes * 60_000L)
                .setPersisted(true)
                .build()
            if (scheduler(c).schedule(job) == JobScheduler.RESULT_SUCCESS) {
                prefs(c).edit().putInt("minutes", minutes).putString("owner", profile)
                    .putString("device", digest(target.address)).apply()
            }
        }

        private fun status(c: Context): Map<String, Any> {
            val p = prefs(c)
            val minutes = p.getInt("minutes", 0)
            val target = device(c)
            val profile = owner(read(c))
            val ready = target != null && profile != null &&
                (minutes == 0 || (p.getString("device", null) == digest(target.address) &&
                    p.getString("owner", null) == profile))
            return mapOf("minutes" to minutes, "ready" to ready,
                "lastResult" to (if (active != null) "running" else p.getString("result", "").orEmpty()),
                "lastAt" to p.getLong("time", 0L))
        }

        fun register(a: Activity, engine: FlutterEngine) {
            MethodChannel(engine.dartExecutor.binaryMessenger, "meshup/watch-auto")
                .setMethodCallHandler { call, result ->
                    try {
                        when (call.method) {
                            "status" -> result.success(status(a))
                            "configure" -> {
                                configure(a, requireNotNull(call.argument<Int>("minutes")))
                                result.success(status(a))
                            }
                            "settings" -> {
                                a.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", a.packageName, null)))
                                result.success(null)
                            }
                            else -> result.notImplemented()
                        }
                    } catch (_: Exception) {
                        result.error("unavailable", "Watch settings unavailable", null)
                    }
                }
        }
    }

    private val ui = Handler(Looper.getMainLooper())
    private var params: JobParameters? = null
    private var engine: FlutterEngine? = null
    private var serial: BandSerialSession? = null

    override fun onStartJob(job: JobParameters): Boolean {
        if (manual != 0 || active != null || prefs(this).getInt("minutes", 0) == 0) return false
        params = job
        active = this
        ui.postDelayed({ finish(if (serial == null) "data_error" else "error") }, 95_000)
        ui.post {
            if (params !== job) return@post
            try {
                if (target() == null) finish("error") else fetch(job)
            } catch (_: Throwable) { finish("data_error") }
        }
        return true
    }

    private fun target(): BluetoothDevice? = device(this)?.takeIf {
        digest(it.address) == prefs(this).getString("device", null)
    }

    private fun currentSession(): String? = read(this)?.takeIf {
        val expected = prefs(this).getString("owner", null)
        expected != null && expected == owner(it)
    }

    private fun fetch(job: JobParameters) {
        val runtime = FlutterEngine(applicationContext)
        engine = runtime
        val channel = MethodChannel(runtime.dartExecutor.binaryMessenger, "meshup/watch-job")
        channel.setMethodCallHandler { call, result ->
            if (params !== job || engine !== runtime) {
                result.success(null)
            } else when (call.method) {
                "session" -> result.success(currentSession())
                "complete" -> {
                    val payload = call.arguments as? String
                    result.success(null)
                    ui.post {
                        if (params !== job || engine !== runtime) return@post
                        engine = null
                        runtime.destroy()
                        if (payload.isNullOrBlank() || payload.toByteArray().size > 64000 ||
                            currentSession() == null) finish("data_error")
                        else transmit(payload)
                    }
                }
                else -> result.notImplemented()
            }
        }
        val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        runtime.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, "watchBackgroundMain"))
    }

    private fun transmit(payload: String) {
        val target = target()
        if (target == null || manual != 0) { finish("error"); return }
        try {
            val session = BandSerialSession(applicationContext, Intent().putExtra("schedule", payload)) {
                finish(it)
            }
            serial = session
            session.start(target)
        } catch (_: Throwable) { finish("error") }
    }

    private fun finish(result: String, stopped: Boolean = false) {
        val job = params ?: return
        params = null
        active = null
        ui.removeCallbacksAndMessages(null)
        serial?.dispose()
        serial = null
        engine?.destroy()
        engine = null
        prefs(this).edit().putString("result", result)
            .putLong("time", System.currentTimeMillis()).apply()
        if (!stopped) jobFinished(job, false)
    }

    override fun onStopJob(job: JobParameters): Boolean {
        finish("error", stopped = true)
        return false
    }

    override fun onDestroy() {
        finish("error", stopped = true)
        super.onDestroy()
    }
}
