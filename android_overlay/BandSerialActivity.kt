package ru.meshup.meshup_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.bluetooth.BluetoothSocketException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Base64
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONArray
import org.json.JSONObject
import rikka.shizuku.Shizuku
import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.concurrent.thread

/** Request code for the offline pairing file picker. */
private const val REQ_KEY_FILES = 19

/** Request code for the Shizuku permission dialog. */
private const val REQ_SHIZUKU = 20

/** Private, offline installer. The only reachable peripheral is selected in native UI. */
class BandSerialActivity : Activity() {
    private var session: BandSerialSession? = null

    private val shizukuPermissionListener =
        Shizuku.OnRequestPermissionResultListener { code, result ->
            if (code == REQ_SHIZUKU) session?.onShizukuPermission(result == PackageManager.PERMISSION_GRANTED)
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WatchAutoJob.manualOpened()
        runCatching { Shizuku.addRequestPermissionResultListener(shizukuPermissionListener) }
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= 31 &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), 18)
        } else chooseDevice()
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, names, results)
        if (code != 18) return
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) chooseDevice()
        else {
            NativeDiagnostics.record(NativeDiagnostic.WATCH_BLUETOOTH_PERMISSION)
            fail("Для подключения разреши доступ к устройствам поблизости.")
        }
    }

    private fun fail(reason: String) {
        if (isFinishing || isDestroyed) return
        AlertDialog.Builder(this).setMessage(reason)
            .setPositiveButton("Закрыть") { _, _ -> finish() }
            .setOnCancelListener { finish() }.show()
    }

    @SuppressLint("MissingPermission")
    private fun chooseDevice() {
        val bands = runCatching {
            val adapter = requireNotNull(getSystemService(BluetoothManager::class.java)?.adapter)
            check(adapter.isEnabled)
            val band = Regex("""(?i)\b(?:smart|mi)\s*band\s*10\b(?!\s*(?:Pro|Active))""")
            adapter.bondedDevices.mapNotNull { device ->
                val name = device.name ?: return@mapNotNull null
                if (band.containsMatchIn(name)) "${name.take(65)} · …${device.address.takeLast(5)}" to device
                else null
            }
        }.getOrNull()
        if (bands.isNullOrEmpty()) {
            NativeDiagnostics.record(NativeDiagnostic.WATCH_BLUETOOTH_NO_DEVICE)
            fail("Включи Bluetooth и проверь, что Smart Band 10 есть в списке сопряжённых устройств Android.")
            return
        }
        AlertDialog.Builder(this).setTitle("Выбери свой браслет")
            .setItems(bands.map { it.first }.toTypedArray()) { _, index ->
                runCatching { showInstaller(bands[index].second) }
                    .onFailure { fail("Не удалось открыть встроенный установщик.") }
            }
            .setNegativeButton("Отмена") { _, _ -> finish() }
            .setOnCancelListener { finish() }.show()
    }

    private fun showInstaller(device: BluetoothDevice) {
        val next = BandSerialSession(this, intent)
        session = next
        setContentView(next.start(device))
    }

    override fun onDestroy() {
        runCatching { Shizuku.removeRequestPermissionResultListener(shizukuPermissionListener) }
        session?.dispose()
        session = null
        WatchAutoJob.manualClosed()
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (session?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }
}

/** Main-thread owner of one offline installer and one selected Bluetooth device. */
internal class BandSerialSession(
    private val context: Context,
    private val intent: Intent,
    private val onFinished: ((String) -> Unit)? = null
) {
    private val ui = Handler(Looper.getMainLooper())
    private var browser: WebView? = null
    private var port: BandPort? = null
    private var fileChooser: ValueCallback<Array<Uri>>? = null

    private var ended = false

    fun start(device: BluetoothDevice): WebView {
        check(!ended && browser == null)
        return try {
            createView(device)
        } catch (error: Throwable) {
            dispose()
            throw error
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    @Suppress("DEPRECATION")
    private fun createView(device: BluetoothDevice): WebView {
        val page = context.assets.open("band/installer.html").bufferedReader().use { it.readText() }
        val bridge = BandPort(device)
        port = bridge
        val view = WebView(context)
        browser = view
        view.settings.apply {
            blockNetworkLoads = true
            allowFileAccess = false
            allowContentAccess = false
            allowFileAccessFromFileURLs = false
            allowUniversalAccessFromFileURLs = false
            javaScriptCanOpenWindowsAutomatically = false
            javaScriptEnabled = true
            domStorageEnabled = false
            saveFormData = false
        }
        if (Build.VERSION.SDK_INT >= 26) view.importantForAutofill = android.view.View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
        view.webViewClient = object : WebViewClient() {
            private var launched = false

            override fun onPageFinished(view: WebView, url: String) {
                if (ended || launched || onFinished == null || browser !== view) return
                launched = true
                view.evaluateJavascript(
                    "if (typeof window.meshupAutoSync === 'function') window.meshupAutoSync(); else BandPort.autoFinished();",
                    null
                )
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest) =
                WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
        }
        view.webChromeClient = object : WebChromeClient() {
            @Suppress("DEPRECATION")
            override fun onShowFileChooser(
                webView: WebView,
                callback: ValueCallback<Array<Uri>>,
                params: WebChromeClient.FileChooserParams
            ): Boolean {
                fileChooser?.onReceiveValue(null)
                fileChooser = callback
                val host = context as? Activity
                if (host == null) {
                    fileChooser = null
                    return false
                }
                return try {
                    host.startActivityForResult(
                        Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                putExtra(
                                    DocumentsContract.EXTRA_INITIAL_URI,
                                    DocumentsContract.buildDocumentUri(
                                        "com.android.externalstorage.documents",
                                        "primary:${Environment.DIRECTORY_DOWNLOADS}"
                                    )
                                )
                            }
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf(
                                    "application/zip",
                                    "application/x-zip-compressed",
                                    "application/octet-stream",
                                    "text/plain",
                                    "application/json",
                                    "application/vnd.sqlite3"
                                )
                            )
                        },
                        REQ_KEY_FILES
                    )
                    true
                } catch (_: Exception) {
                    fileChooser = null
                    false
                }
            }
        }
        view.addJavascriptInterface(bridge, "BandPort")
        view.loadDataWithBaseURL("https://localhost/", page, "text/html", "UTF-8", null)
        return view
    }

    private inner class BandPort(private val device: BluetoothDevice) {
        @SuppressLint("MissingPermission")
        private val pairingVault = BandPairingVault(context.applicationContext, device.address)

        @JavascriptInterface @Synchronized
        fun hasSaved(): Boolean = !disposed && pairingVault.hasSaved()

        @JavascriptInterface @Synchronized
        fun load(): String = if (disposed) "" else pairingVault.load()

        @JavascriptInterface @Synchronized
        fun save(pair: String, device: String): Boolean =
            !disposed && pairingVault.save(pair, device.trim())

        @JavascriptInterface @Synchronized
        fun forget(): Boolean = !disposed && pairingVault.forget()

        // --- pairing through Shizuku: reads Mi Fitness data with the shell identity ---

        @JavascriptInterface
        fun shizukuState(): String = when {
            !MiFitnessAccess.binderAlive() -> "unavailable"
            MiFitnessAccess.granted() -> "granted"
            else -> "denied"
        }

        @JavascriptInterface
        fun shizukuRequest() {
            if (disposed) return
            ui.post { MiFitnessAccess.requestPermission(REQ_SHIZUKU) }
        }

        @JavascriptInterface
        fun readMiFitness() {
            if (disposed) return
            ui.post { MiFitnessAccess.connect(context.applicationContext) { ready ->
                if (disposed) return@connect
                if (!ready) {
                    emitKeyFiles(null, "no_access")
                    return@connect
                }
                thread(name = "mifitness-read") {
                    val files = MiFitnessAccess.readKeyContexts()
                    emitKeyFiles(files, if (files.isEmpty()) "none" else null)
                }
            } }
        }

        private fun emitKeyFiles(files: List<Pair<String, String>>?, error: String?) {
            val json = JSONObject()
            if (files.isNullOrEmpty()) {
                json.put("error", error ?: "none")
            } else {
                val list = JSONArray()
                for ((name, text) in files) {
                    list.put(JSONObject().put("name", name).put("text", text))
                }
                json.put("files", list)
            }
            ui.post {
                if (!ended && port === this) {
                    browser?.evaluateJavascript(
                        "window.bandKeyFiles(" + JSONObject.quote(json.toString()) + ")", null
                    )
                }
            }
        }

        private val sender = Executors.newSingleThreadExecutor()
        private var active: BluetoothSocket? = null
        private var ready = false
        private var closing = false
        private var closeRequested = false
        private var disposed = false
        private var pending = 0

        private var outcome = "error"

        @JavascriptInterface @Synchronized
        fun autoFinished() {
            val callback = onFinished ?: return
            val result = outcome
            ui.post {
                if (!ended && port === this) {
                    this@BandSerialSession.dispose()
                    callback(result)
                }
            }
        }

        @JavascriptInterface @Synchronized
        fun syncEvent(event: String) {
            if (disposed) return
            if (event == "ack") outcome = "ack"
            else if (outcome != "ack" && event in listOf("written", "unconfirmed", "timeout")) {
                outcome = "unconfirmed"
            }
            NativeDiagnostics.record(when (event) {
                "written" -> NativeDiagnostic.WATCH_SYNC_DIRECT_WRITTEN
                "unconfirmed" -> NativeDiagnostic.WATCH_SYNC_DIRECT_UNCONFIRMED
                "send" -> NativeDiagnostic.WATCH_SYNC_DIRECT_SEND
                "ack" -> NativeDiagnostic.WATCH_SYNC_DIRECT_ACK
                "timeout" -> NativeDiagnostic.WATCH_SYNC_DIRECT_TIMEOUT
                else -> NativeDiagnostic.WATCH_SYNC_DIRECT_ERROR
            })
        }

        @JavascriptInterface
        fun schedule(): String = intent.getStringExtra("schedule").orEmpty()

        @JavascriptInterface
        fun hasPackage(): Boolean = intent.hasExtra("sha")

        @JavascriptInterface @Synchronized
        fun reuse(): Boolean {
            if (disposed || closing || !ready || active?.isConnected != true) return false
            NativeDiagnostics.record(NativeDiagnostic.WATCH_BLUETOOTH_REUSED)
            return true
        }

        private fun event(type: String, data: String = "") {
            ui.post {
                if (!ended && port === this) {
                    browser?.evaluateJavascript("window.bandEvent('$type',${JSONObject.quote(data)})", null)
                }
            }
        }

        @JavascriptInterface
        fun file(): String = runCatching {
            val hash = requireNotNull(intent.getStringExtra("sha"))
            require(hash.matches(Regex("[a-f0-9]{64}")))
            val apk = File(context.cacheDir, "watch/$hash.rpk")
            require(apk.length() in 100L..4194304L)
            val bytes = apk.readBytes()
            require(MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) } == hash)
            Base64.encodeToString(bytes, Base64.NO_WRAP)
        }.getOrElse { "" }

        @Synchronized
        private fun stop(
            socket: BluetoothSocket?,
            error: String? = null,
            diagnostic: NativeDiagnostic? = null,
            retryable: Boolean = false
        ) {
            if (active !== socket || closing) return
            active = null
            ready = false
            pending = 0
            diagnostic?.let(NativeDiagnostics::record)
            if (!disposed && error != null) event(if (retryable) "retryable" else "error", error)
            if (socket != null) {
                closing = true
                thread(name = "band-close") {
                    runCatching { socket.close() }
                        .onFailure { NativeDiagnostics.record(NativeDiagnostic.WATCH_BLUETOOTH_CLOSE_ERROR) }
                    synchronized(this) {
                        closing = false
                        signalClosed()
                    }
                }
            } else {
                signalClosed()
            }
        }

        private fun signalClosed() {
            if (!disposed && closeRequested) event("closed")
            closeRequested = false
        }

        @JavascriptInterface @Synchronized
        fun close() {
            closeRequested = true
            if (!closing) stop(active)
        }

        @Synchronized
        fun dispose() {
            disposed = true
            stop(active)
            sender.shutdownNow()
        }

        @SuppressLint("MissingPermission")
        @JavascriptInterface @Synchronized
        fun open() {
            if (disposed) return
            if (active != null || closing) {
                event("error", "Предыдущее Bluetooth-соединение ещё закрывается.")
                return
            }
            var leDevice = false
            val socket = runCatching {
                val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter
                if (adapter?.isEnabled != true) {
                    stop(null, "Включи Bluetooth в настройках телефона.", NativeDiagnostic.WATCH_BLUETOOTH_CONNECT_ERROR)
                    return
                }
                if (device.bondState != BluetoothDevice.BOND_BONDED) {
                    stop(null, "Эта запись больше не сопряжена. Проверь браслет в настройках Bluetooth Android.", NativeDiagnostic.WATCH_BLUETOOTH_NO_DEVICE)
                    return
                }
                leDevice = device.type == BluetoothDevice.DEVICE_TYPE_LE
                NativeDiagnostics.record(NativeDiagnostic.WATCH_BLUETOOTH_OPEN)
                device.createRfcommSocketToServiceRecord(UUID.fromString("00001101-0000-1000-8000-00805f9b34fb"))
            }.getOrNull() ?: return stop(null, "Не удалось создать Bluetooth-соединение.", NativeDiagnostic.WATCH_BLUETOOTH_CONNECT_ERROR)
            active = socket
            val timeout = Runnable {
                synchronized(this) {
                    if (!ready) stop(socket, "Браслет не ответил за 20 секунд.", NativeDiagnostic.WATCH_BLUETOOTH_TIMEOUT)
                }
            }
            ui.postDelayed(timeout, 20000)
            thread(name = "band-reader") {
                var connected = false
                val connectStartedAt = SystemClock.elapsedRealtime()
                try {
                    socket.connect()
                    synchronized(this) {
                        if (active !== socket) return@thread
                        ready = true
                        connected = true
                        NativeDiagnostics.record(NativeDiagnostic.WATCH_BLUETOOTH_CONNECTED)
                        event("open")
                    }
                    ui.removeCallbacks(timeout)
                    val input = socket.inputStream
                    val buffer = ByteArray(8192)
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        synchronized(this) {
                            if (active !== socket) return@thread
                            event("data", Base64.encodeToString(buffer, 0, n, Base64.NO_WRAP))
                        }
                    }
                    stop(socket, "Браслет закрыл Bluetooth-соединение.", NativeDiagnostic.WATCH_BLUETOOTH_PEER_CLOSED)
                } catch (_: SecurityException) {
                    stop(socket, "Разреши МЭШапу доступ к устройствам поблизости.", NativeDiagnostic.WATCH_BLUETOOTH_PERMISSION)
                } catch (error: Exception) {
                    val elapsed = SystemClock.elapsedRealtime() - connectStartedAt
                    val errorCode = if (Build.VERSION.SDK_INT >= 34 && error is BluetoothSocketException) {
                        error.errorCode
                    } else null
                    val retryable = !connected && !leDevice && elapsed < 1000 &&
                        error is IOException && isTransientConnectError(errorCode)
                    val message = when {
                        connected -> "Пропала связь с браслетом."
                        leDevice -> "Android видит эту запись как Bluetooth LE, а Bluetooth Classic не открылся. Для такой записи попробуй уже настроенный Gadgetbridge."
                        else -> "Android не открыл Bluetooth Classic. Закрой Mi Fitness, оставь браслет рядом и повтори проверку Bluetooth."
                    }
                    val diagnostic = when {
                        connected -> NativeDiagnostic.WATCH_BLUETOOTH_READ_ERROR
                        leDevice -> NativeDiagnostic.WATCH_BLUETOOTH_LE_CONNECT_ERROR
                        else -> NativeDiagnostic.WATCH_BLUETOOTH_CONNECT_ERROR
                    }
                    val code = errorCode?.let { " Код Android Bluetooth: $it." }.orEmpty()
                    stop(socket, message + code, diagnostic, retryable)
                } finally {
                    ui.removeCallbacks(timeout)
                }
            }
        }

        @SuppressLint("MissingPermission")
        private fun isTransientConnectError(errorCode: Int?): Boolean {
            if (errorCode != null &&
                errorCode != BluetoothSocketException.UNSPECIFIED &&
                errorCode != BluetoothSocketException.SOCKET_CLOSED &&
                errorCode != BluetoothSocketException.SOCKET_CONNECTION_FAILURE
            ) return false
            return runCatching {
                context.getSystemService(BluetoothManager::class.java)?.adapter?.isEnabled == true &&
                    device.bondState == BluetoothDevice.BOND_BONDED
            }.getOrDefault(false)
        }

        @JavascriptInterface @Synchronized
        fun write(base64: String) {
            if (disposed) return
            val socket = active
            if (socket == null || !ready || base64.length > 6000000 || pending >= 32)
                return stop(socket, "Не удалось отправить данные на браслет.", NativeDiagnostic.WATCH_BLUETOOTH_WRITE_ERROR)
            pending++
            sender.execute {
                synchronized(this) { if (active !== socket) return@execute }
                val timeout = Runnable { stop(socket, "Превышено время отправки.", NativeDiagnostic.WATCH_BLUETOOTH_WRITE_ERROR) }
                ui.postDelayed(timeout, 15000)
                try {
                    val bytes = Base64.decode(base64, Base64.NO_WRAP)
                    socket.outputStream.apply { write(bytes); flush() }
                    synchronized(this) {
                        if (active === socket) {
                            pending--
                            event("written")
                        }
                    }
                } catch (_: Exception) {
                    stop(socket, "Ошибка передачи данных.", NativeDiagnostic.WATCH_BLUETOOTH_WRITE_ERROR)
                } finally {
                    ui.removeCallbacks(timeout)
                }
            }
        }
    }

    /** Notifies the page that the Shizuku permission dialog was answered. */
    fun onShizukuPermission(granted: Boolean) {
        ui.post {
            if (!ended) {
                browser?.evaluateJavascript(
                    "window.bandShizuku(" + JSONObject.quote(if (granted) "granted" else "denied") + ")", null
                )
            }
        }
    }

    /** Routes the pairing file picker result back to the waiting WebView. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_KEY_FILES) return false
        val callback = fileChooser ?: return true
        fileChooser = null
        callback.onReceiveValue(
            if (resultCode == Activity.RESULT_OK) collectUris(data) else emptyArray()
        )
        return true
    }

    private fun collectUris(data: Intent?): Array<Uri> {
        val clip = data?.clipData
        if (clip != null) return Array(clip.itemCount) { clip.getItemAt(it).uri }
        return data?.data?.let { arrayOf(it) } ?: emptyArray()
    }

    fun dispose() {
        if (ended) return
        ended = true
        fileChooser?.onReceiveValue(null)
        fileChooser = null
        port?.dispose()
        port = null
        ui.removeCallbacksAndMessages(null)
        browser?.apply {
            removeJavascriptInterface("BandPort")
            stopLoading()
            (parent as? android.view.ViewGroup)?.removeView(this)
            destroy()
        }
        browser = null
    }
}
