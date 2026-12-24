package ru.meshup.meshup_app

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebStorage
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            window.setHideOverlayWindows(true)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    private val frogModelDelegate = lazy { FrogModels(this){owner->localReader.supportsOwner(owner)} }
    private val frogModels by frogModelDelegate
    override fun onPause(){if(frogModelDelegate.isInitialized())frogModels.cancel();super.onPause()}
    override fun onWindowFocusChanged(hasFocus:Boolean){super.onWindowFocusChanged(hasFocus);if(!hasFocus&&frogModelDelegate.isInitialized())frogModels.cancel()}
    override fun onTrimMemory(level:Int){super.onTrimMemory(level);if(level>=android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW&&frogModelDelegate.isInitialized())frogModels.memoryPressure()}
    override fun onDestroy(){if(frogModelDelegate.isInitialized())frogModels.close();super.onDestroy()}
    private var documentScreenshots = false
    private var activityStarted = false
    private var screenCaptureCallback: android.app.Activity.ScreenCaptureCallback? = null

    override fun onStart() {
        super.onStart()
        activityStarted = true
        updateScreenCaptureCallback()
    }

    override fun onStop() {
        activityStarted = false
        updateScreenCaptureCallback()
        super.onStop()
    }

    private fun updateScreenCaptureCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        if (documentScreenshots && activityStarted) {
            if (screenCaptureCallback != null) return
            val callback = android.app.Activity.ScreenCaptureCallback {
                if (documentScreenshots && activityStarted) {
                    android.widget.Toast.makeText(
                        this, "Снимок может содержать данные из документов. Проверьте его перед отправкой.",
                        android.widget.Toast.LENGTH_LONG
                    ).show()
                }
            }
            registerScreenCaptureCallback(mainExecutor, callback)
            screenCaptureCallback = callback
        } else {
            screenCaptureCallback?.let { unregisterScreenCaptureCallback(it) }
            screenCaptureCallback = null
        }
    }

    companion object {
        internal fun watchSession(context: Context): String? =
            readEntry(context, SESSION_KEY_ALIAS, VAULT_PREFS, VAULT_SESSION_KEY)

        // An unreadable or malformed encrypted entry is NOT an empty vault.
        internal fun readerDemoVaultEmpty(context: Context): Boolean =
            !context.getSharedPreferences(VAULT_PREFS, Context.MODE_PRIVATE).contains(VAULT_SESSION_KEY)

        private fun readEntry(applicationContext: Context,
            keyAlias: String,
            prefsName: String,
            entryKey: String
        ): String? {
            val prefs = applicationContext.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
            val stored = prefs.getString(entryKey, null) ?: return null
            val sep = stored.indexOf(':')
            if (sep <= 0 || sep >= stored.length - 1) return null
            val iv = Base64.decode(stored.substring(0, sep), Base64.NO_WRAP)
            val ciphertext = Base64.decode(stored.substring(sep + 1), Base64.NO_WRAP)
            val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
            val entry = ks.getEntry(keyAlias, null) as? KeyStore.SecretKeyEntry ?: return null
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, entry.secretKey, GCMParameterSpec(GCM_TAG_BITS, iv))
            val plainBytes = cipher.doFinal(ciphertext)
            return try { String(plainBytes, Charsets.UTF_8) } finally { plainBytes.fill(0) }
        }

        // Preserve FIFO writes/wipes even if Android recreates the Activity.
        private val pinIo = java.util.concurrent.Executors.newSingleThreadExecutor()
        private const val CHANNEL = "ru.meshup/native"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val SESSION_KEY_ALIAS = "ru.meshup.session_master_key.v1"
        private const val CACHE_ALIAS = "ru.meshup.offline_key.v1"
        private const val CACHE_ENTRY = "enc_diary_v1"
        private const val PIN_KEY_ALIAS = "ru.meshup.pin_vault_key.v1"
        private const val VAULT_PREFS = "meshup_secure_vault"
        private const val VAULT_SESSION_KEY = "enc_session_v1"
        private const val PIN_PREFS = "meshup_pin_vault"
        private const val PIN_RECORD_KEY = "enc_pin_record_v1"
        private const val GCM_TAG_BITS = 128

        // OWASP-grade PBKDF2-HMAC-SHA256 parameters for PIN one-way hashing
        private const val PBKDF2_ALGO = "PBKDF2WithHmacSHA256"
        private const val PBKDF2_ITERATIONS = 210_000
        private const val PBKDF2_KEY_BITS = 256
        private const val SALT_BYTES = 32

        private const val REQ_POST_NOTIFICATIONS = 4410
        private const val REQ_PICK_TEXT_FILE = 4411
        private const val MAX_IMPORT_BYTES = 2 * 1024 * 1024 // 2 MB cap

        private val SAFE_COOKIE_NAME = Regex("^[A-Za-z0-9_.-]{1,64}$")
        private val SAFE_SUBDIR_RE = Regex("^[A-Za-zА-Яа-яЁё0-9 _.-]{1,48}$")
        private val VALID_PIN_RE = Regex("^\\d{4,8}$")
        private val TRUSTED_COOKIE_HOSTS = listOf(
            "https://school.mos.ru"
        )
        private val DEFAULT_READ_COOKIE_URLS = listOf(
            "https://school.mos.ru/",
            "https://school.mos.ru/diary/",
            "https://school.mos.ru/diary/schedules/day",
            "https://school.mos.ru/v3/",
            "https://school.mos.ru/v2/",
            "https://school.mos.ru/api/",
            "https://school.mos.ru/portfolio/",
            "https://school.mos.ru/contests/"
        )
    }

    private val localReader by lazy { LocalReaderBridge(this) }
    private var pendingNotifPermissionResult: MethodChannel.Result? = null
    private var pendingPickFileResult: MethodChannel.Result? = null
    private var biometricInFlight = false
    private val watchSync by lazy { WatchSyncBridge.shared(applicationContext) }

    private val cacheQueue = java.util.concurrent.Executors.newSingleThreadExecutor()
    // If the system boot counter is unavailable, restarting the process can
    // only lengthen an active penalty, never shorten it.
    private val processEpoch = java.util.UUID.randomUUID().toString()
    private fun bootEpoch(): String = try {
        android.provider.Settings.Global.getInt(contentResolver, android.provider.Settings.Global.BOOT_COUNT).toString()
    } catch (_: Exception) { processEpoch }

    private var diagnostics: NativeDiagnostics.Binding? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        diagnostics = NativeDiagnostics.Binding(flutterEngine.dartExecutor.binaryMessenger)
        WatchSyncBridge.eraseLegacy(applicationContext)
        ApkUpdater(this).register(flutterEngine)
        WatchInstaller(this).register(flutterEngine)
        WatchAutoJob.register(this, flutterEngine)
        NotificationReceiver.ensureChannel(applicationContext)
        localReader.register(flutterEngine)
        frogModels.register(flutterEngine)
        FrogMediaPresence.register(this, flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "releaseInstallContext" -> {
                    try {
                        @Suppress("DEPRECATION")
                        val info = packageManager.getPackageInfo(packageName, 0)
                        @Suppress("DEPRECATION")
                        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)
                            info.longVersionCode else info.versionCode.toLong()
                        result.success(mapOf("version" to (info.versionName ?: ""),
                            "build" to code, "package" to packageName, "sdk" to Build.VERSION.SDK_INT,
                            "abis" to Build.SUPPORTED_ABIS.toList()))
                    } catch (_: PackageManager.NameNotFoundException) {
                        result.error("version_unavailable", "Не удалось определить установленный пакет.", null)
                    }
                }

                // ---------------- SESSION KEYSTORE VAULT ----------------
                "saveSecureSession" -> {
                    val payload = call.argument<String>("payload") ?: ""
                    if(localReader.isNewOwner(payload))frogModels.forget(localReader.oldOwner())
                    localReader.onSessionChanging(payload)
                    try {
                        WatchAutoJob.accountChanged(this, payload)
                        // Revoke the previous owner even if the vault write subsequently fails.
                        WatchSyncBridge.session(payload)
                        if (payload.isBlank()) {
                            deleteEncryptedEntry(VAULT_PREFS, VAULT_SESSION_KEY)
                        } else {
                            saveEncryptedEntry(
                                SESSION_KEY_ALIAS,
                                VAULT_PREFS,
                                VAULT_SESSION_KEY,
                                payload
                            )
                        }
                        result.success(true)
                    } catch (_: Exception) {
                        WatchSyncBridge.session(null)
                        result.error("VAULT_WRITE_ERR", "Secure storage write failed", null)
                    }
                }

                "loadSecureSession" -> {
                    try {
                        val raw = loadEncryptedEntry(SESSION_KEY_ALIAS, VAULT_PREFS, VAULT_SESSION_KEY)
                        WatchSyncBridge.session(raw)
                        result.success(raw)
                    } catch (_: Exception) {
                        WatchSyncBridge.session(null)
                        deleteEncryptedEntry(VAULT_PREFS, VAULT_SESSION_KEY)
                        result.success(null)
                    }
                }

                "watchStopSharing" -> { WatchSyncBridge.stopSharing(); result.success(true) }
                "deleteSecureSession" -> {
                    frogModels.forget(localReader.oldOwner())
                    localReader.revokeAttachmentAccess()
                    WatchSyncBridge.session(null)
                    WatchAutoJob.disable(this)
                    try {
                        check(WatchSyncBridge.eraseLegacy(this))
                        deleteEncryptedEntry(VAULT_PREFS, VAULT_SESSION_KEY)
                        resetKeystoreKey(SESSION_KEY_ALIAS)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "saveDiaryCache", "loadDiaryCache", "clearDiaryCache" -> {
                    cacheQueue.execute {
                        try {
                            val value: Any? = when (call.method) {
                                "saveDiaryCache" -> {
                                    val raw = call.argument<String>("payload") ?: error("missing")
                                    require(raw.toByteArray(Charsets.UTF_8).size <= 8 * 1024 * 1024)
                                    saveEncryptedEntry(CACHE_ALIAS, VAULT_PREFS, CACHE_ENTRY, raw)
                                    true
                                }
                                "loadDiaryCache" -> loadEncryptedEntry(CACHE_ALIAS, VAULT_PREFS, CACHE_ENTRY)
                                else -> {
                                    resetKeystoreKey(CACHE_ALIAS)
                                    deleteEncryptedEntry(VAULT_PREFS, CACHE_ENTRY)
                                    true
                                }
                            }
                            runOnUiThread { result.success(value) }
                        } catch (_: Exception) {
                            runOnUiThread { result.error("CACHE_ERR", "Private cache unavailable", null) }
                        }
                    }
                }

                "setSecureScreen" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    try {
                        runOnUiThread {
                            if (enabled) {
                                window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            } else {
                                window?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                        }
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                // ---------------- SECURE APP PIN & BIOMETRICS ----------------
                "pinLength" -> result.success(loadPinRecord()?.optInt("length",4) ?: 4)
                "hasAppPin" -> {
                    result.success(getSharedPreferences(PIN_PREFS, Context.MODE_PRIVATE).contains(PIN_RECORD_KEY))
                }

                "getPinLockoutSec" -> {
                    result.success(storedLockoutSeconds())
                }

                "setAppPin" -> {
                    val pin = call.argument<String>("pin") ?: ""
                    if (!VALID_PIN_RE.matches(pin) || pin.length < 6) {
                        result.error("INVALID_PIN", "New PIN must be 6-8 digits", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            setNewPinRecord(pin)
                            runOnUiThread { result.success(true) }
                        } catch (_: Exception) {
                            runOnUiThread {
                                result.error("PIN_SET_ERR", "Unable to store PIN securely", null)
                            }
                        }
                    }.start()
                }

                "verifyAppPin" -> {
                    val pin = call.argument<String>("pin") ?: ""
                    Thread {
                        val response = try { verifyPinAttempt(pin) } catch (_: Exception) {
                            mapOf("ok" to false, "failedAttempts" to 0, "lockoutSec" to 30)
                        }
                        runOnUiThread { result.success(response) }
                    }.start()
                }

                "clearAppPin" -> {
                    try {
                        deleteEncryptedEntry(PIN_PREFS, PIN_RECORD_KEY)
                        resetKeystoreKey(PIN_KEY_ALIAS)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "isBiometricAvailable" -> {
                    try {
                        val bm = BiometricManager.from(applicationContext)
                        val status = bm.canAuthenticate(
                            BiometricManager.Authenticators.BIOMETRIC_STRONG
                        )
                        result.success(status == BiometricManager.BIOMETRIC_SUCCESS)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "authenticateBiometric" -> {
                    if (biometricInFlight) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val title = call.argument<String>("title") ?: "Вход в МЭШап"
                    val subtitle = call.argument<String>("subtitle")
                        ?: "Приложите палец к сканеру отпечатков"
                    val negativeText = call.argument<String>("negativeText") ?: "Ввести ПИН-код"
                    promptBiometric(title, subtitle, negativeText, result)
                }

                // ---------------- LOCAL EVENT NOTIFICATIONS ----------------
                "areNotificationsEnabled" -> {
                    try {
                        val enabled = NotificationManagerCompat.from(applicationContext)
                            .areNotificationsEnabled()
                        result.success(enabled)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                        NotificationReceiver.ensureChannel(applicationContext)
                        result.success(
                            NotificationManagerCompat.from(applicationContext)
                                .areNotificationsEnabled()
                        )
                    } else {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS
                        ) == PackageManager.PERMISSION_GRANTED
                        if (granted) {
                            NotificationReceiver.ensureChannel(applicationContext)
                            result.success(true)
                        } else {
                            pendingNotifPermissionResult?.success(false)
                            pendingNotifPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_POST_NOTIFICATIONS
                            )
                        }
                    }
                }

                "watchDocumentScreenshots" -> {
                    documentScreenshots = call.arguments == true
                    updateScreenCaptureCallback()
                    result.success(null)
                }

                "setLockScreenNotificationText" -> {
                    NotificationReceiver.setLockScreenText(applicationContext, call.arguments == true)
                    result.success(null)
                }

                "scheduleNotifications" -> {
                    val rawList = call.argument<List<Map<String, Any?>>>("items") ?: emptyList()
                    try {
                        NotificationReceiver.replaceScheduledAlarms(applicationContext, rawList)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "cancelAllNotifications" -> {
                    try {
                        NotificationReceiver.cancelAllAlarms(applicationContext, clearSaved = true)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "eraseAccountNotifications" -> {
                    try {
                        NotificationReceiver.eraseAccountNotifications(applicationContext)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "showTestNotification" -> {
                    val title = call.argument<String>("title") ?: "МЭШап"
                    val body = call.argument<String>("body")
                        ?: "Уведомления о ваших событиях работают исправно!"
                    try {
                        NotificationReceiver.postNotification(applicationContext, 999_001, title, body)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                // ---------------- MESH COOKIES & DOWNLOADS ----------------
                "getCookies" -> {
                    val requested = call.argument<List<String>>("urls") ?: DEFAULT_READ_COOKIE_URLS
                    try {
                        val cm = CookieManager.getInstance()
                        cm.setAcceptCookie(true)
                        cm.flush()
                        val map = HashMap<String, String>()
                        for (u in requested) {
                            if (!isTrustedMosUrl(u)) continue
                            val raw = cm.getCookie(u)
                            if (!raw.isNullOrBlank()) {
                                map[u] = raw
                            }
                        }
                        result.success(map)
                    } catch (_: Exception) {
                        result.error("COOKIE_ERR", "Cookie read failed", null)
                    }
                }

                "setCookies" -> {
                    val token = stripCtl(call.argument<String>("token") ?: "")
                    val cookieHeader = stripCtl(call.argument<String>("cookieHeader") ?: "")
                    try {
                        val cm = CookieManager.getInstance()
                        cm.setAcceptCookie(true)
                        if (token.isNotBlank() && !token.contains(';')) {
                            for (host in TRUSTED_COOKIE_HOSTS) {
                                cm.setCookie(
                                    host,
                                    "aupd_token=$token; Path=/; Secure; HttpOnly; SameSite=Lax"
                                )
                            }
                        }
                        if (cookieHeader.isNotBlank()) {
                            for (pair in cookieHeader.split(";")) {
                                val trimmed = pair.trim()
                                val eq = trimmed.indexOf('=')
                                if (eq <= 0) continue
                                val name = trimmed.substring(0, eq).trim()
                                val value = trimmed.substring(eq + 1).trim()
                                if (!SAFE_COOKIE_NAME.matches(name) || value.isEmpty()) continue
                                val httpOnly = "; HttpOnly"
                                cm.setCookie(
                                    "https://school.mos.ru",
                                    "$name=$value; Path=/; Secure$httpOnly; SameSite=Lax"
                                )
                            }
                        }
                        cm.flush()
                        result.success(true)
                    } catch (_: Exception) {
                        result.error("COOKIE_SET_ERR", "Cookie sync failed", null)
                    }
                }

                "clearCookies" -> {
                    try {
                        // Attempt all cleanup even if one store fails. Dart keeps
                        // account erasure pending until the bridge acknowledges it.
                        val storageCleared = try {
                            WebStorage.getInstance().deleteAllData()
                            true
                        } catch (_: Exception) {
                            false
                        }
                        val cacheCleared = try {
                            File(cacheDir, "WebView").deleteRecursively()
                        } catch (_: Exception) {
                            false
                        }
                        val cm = CookieManager.getInstance()
                        cm.removeAllCookies { _ ->
                            // The callback boolean means "any removed", so an
                            // already empty cookie jar is also a successful retry.
                            val empty = try {
                                cm.flush()
                                !cm.hasCookies()
                            } catch (_: Exception) {
                                false
                            }
                            if (empty && storageCleared && cacheCleared) {
                                result.success(true)
                            } else {
                                result.error("COOKIE_CLEAR_ERR", "Cookie clear failed", null)
                            }
                        }
                    } catch (_: Exception) {
                        result.error("COOKIE_CLEAR_ERR", "Cookie clear failed", null)
                    }
                }

                // Pinning is not an export. Never fall back to MediaStore, even if private I/O fails.
                "savePrivatePin", "removePrivatePin", "clearPrivatePins" -> {
                    val store = PrivatePinCache(cacheDir)
                    val id = call.argument<String>("id")
                    val bytes = call.argument<ByteArray>("bytes")
                    pinIo.execute {
                        val ok = runCatching {
                            when (call.method) {
                                "savePrivatePin" -> store.save(id, bytes)
                                "removePrivatePin" -> {
                                    val f = store.file(id)
                                    if (f.isFile) revokeUriPermission(privatePinUri(f), Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    store.remove(id)
                                }
                                else -> {
                                    for (f in store.entries()) {
                                        if (f.isFile) revokeUriPermission(privatePinUri(f), Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    }
                                    store.clear()
                                    // Pre-Android 10 used this app-private legacy subdirectory.
                                    val old = File(cacheDir, "meshup_downloads/Закрепленные")
                                    check(!old.exists() || old.deleteRecursively())
                                }
                            }
                        }.isSuccess
                        runOnUiThread { result.success(ok) }
                    }
                }
                "openPrivatePin" -> {
                    val opened = runCatching {
                        val f = PrivatePinCache(cacheDir).file(call.argument("id"))
                        require(f.isFile && f.length() > 0)
                        val uri = privatePinUri(f)
                        startActivity(Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, call.argument<String>("mime") ?: "application/octet-stream")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        })
                    }.isSuccess
                    result.success(opened)
                }

                "saveDownload" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val fileName = call.argument<String>("fileName") ?: "download.bin"
                    val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                    val openAfter = call.argument<Boolean>("openAfter") ?: false
                    val shareAfter = call.argument<Boolean>("shareAfter") ?: false
                    val subDir = call.argument<String>("subDir")?.trim() ?: ""
                    if (bytes == null) {
                        result.error("BAD_ARGS", "bytes is null", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val resMap = saveBytesToDownloads(
                            bytes = bytes,
                            fileName = fileName,
                            mimeType = mimeType,
                            openAfter = openAfter,
                            shareAfter = shareAfter,
                            subDir = subDir
                        )
                        result.success(resMap)
                    } catch (e: Exception) {
                        result.error("DOWNLOAD_SAVE_ERR", e.message, null)
                    }
                }

                "openSavedFile" -> {
                    val rawUri = call.argument<String>("uri")?.trim() ?: ""
                    val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                    result.success(tryOpenSavedFile(rawUri, mimeType))
                }

                "pickTextFile" -> {
                    try {
                        pendingPickFileResult?.success(null)
                        pendingPickFileResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf("application/json", "text/json", "text/plain", "application/octet-stream")
                            )
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_TEXT_FILE)
                    } catch (e: Exception) {
                        pendingPickFileResult = null
                        result.error("PICK_FILE_ERR", e.message, null)
                    }
                }

                // ---------------- WATCH SYNC (XIAOMI WEARABLE INTERCONNECT) ----------------
                "watchCacheSchedule" -> {
                    val payload = call.argument<String>("payload") ?: ""
                    try {
                        result.success(watchSync.cachePayload(payload, call.argument("owner")))
                    } catch (e: Exception) {
                        result.success(
                            mapOf(
                                "ok" to false,
                                "message" to "Не удалось сохранить расписание для браслета"
                            )
                        )
                    }
                }

                "watchSendSchedule" -> {
                    val payload = call.argument<String>("payload")
                    try {
                        watchSync.sendSchedule(payload, call.argument("owner"), call.argument("node")) { response ->
                            runOnUiThread { result.success(response) }
                        }
                    } catch (e: Exception) {
                        result.success(
                            mapOf(
                                "ok" to false,
                                "message" to "Не удалось отправить расписание на браслет"
                            )
                        )
                    }
                }

                "watchSyncStatus" -> {
                    try {
                        watchSync.refreshStatus { result.success(it) }
                    } catch (e: Exception) {
                        result.success(
                            mapOf(
                                "ok" to false,
                                "message" to "Не удалось получить статус синхронизации"
                            )
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        localReader.dispose()
        FrogMediaPresence.unregister(flutterEngine)
        diagnostics?.dispose()
        diagnostics = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == LocalReaderBridge.PICK) {
            localReader.onActivityResult(resultCode, data)
            return
        }
        if (requestCode == REQ_PICK_TEXT_FILE) {
            val pending = pendingPickFileResult
            pendingPickFileResult = null
            if (pending == null) return
            if (resultCode != RESULT_OK || data?.data == null) {
                pending.success(null)
                return
            }
            val uri = data.data!!
            Thread {
                try {
                    val bytes = readUriCapped(uri, MAX_IMPORT_BYTES)
                    val text = String(bytes, Charsets.UTF_8)
                    val displayName = resolveDisplayName(uri) ?: "settings.json"
                    runOnUiThread {
                        pending.success(mapOf("name" to displayName, "content" to text))
                    }
                } catch (e: Exception) {
                    runOnUiThread {
                        pending.error("READ_FILE_ERR", e.message ?: "Unable to read file", null)
                    }
                }
            }.start()
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            val pending = pendingNotifPermissionResult
            pendingNotifPermissionResult = null
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pending?.success(granted)
        }
    }

    // ---------------- PIN PBKDF2-HMAC-SHA256 + KEYSTORE AES-GCM ----------------

    private fun derivePinHash(pin: String, salt: ByteArray, iterations: Int): ByteArray {
        val chars = pin.toCharArray()
        val spec = PBEKeySpec(chars, salt, iterations, PBKDF2_KEY_BITS)
        try {
            val skf = SecretKeyFactory.getInstance(PBKDF2_ALGO)
            return skf.generateSecret(spec).encoded
        } finally {
            spec.clearPassword()
            chars.fill('\u0000')
        }
    }

    @Synchronized private fun setNewPinRecord(pin: String) {
        val salt = ByteArray(SALT_BYTES)
        SecureRandom().nextBytes(salt)
        val hash = derivePinHash(pin, salt, PBKDF2_ITERATIONS)
        try {
            val obj = JSONObject().apply {
                put("v", 2)
                put("length", pin.length)
                put("iter", PBKDF2_ITERATIONS)
                put("salt", Base64.encodeToString(salt, Base64.NO_WRAP))
                put("hash", Base64.encodeToString(hash, Base64.NO_WRAP))
                put("fails", 0)
                put("lockUntil", 0L)
            }
            saveEncryptedEntry(PIN_KEY_ALIAS, PIN_PREFS, PIN_RECORD_KEY, obj.toString())
        } finally {
            hash.fill(0)
            salt.fill(0)
        }
    }

    private fun loadPinRecord(): JSONObject? {
        return try {
            val raw = loadEncryptedEntry(PIN_KEY_ALIAS, PIN_PREFS, PIN_RECORD_KEY) ?: return null
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }

    @Synchronized private fun remainingLockoutSeconds(record: JSONObject?): Int {
        if (record == null) return 0
        if (record.optLong("lockUntil",0L) <= 0L) return 0
        val epoch = bootEpoch()
        val now = android.os.SystemClock.elapsedRealtime()
        val sameBoot = record.optString("bootEpoch") == epoch
        val until = PinPenalty.deadline(record.optLong("lockUntil"), record.optInt("fails"), sameBoot, now)
        if (!sameBoot) {
            record.put("bootEpoch", epoch)
            record.put("lockUntil", until)
            saveEncryptedEntry(PIN_KEY_ALIAS, PIN_PREFS, PIN_RECORD_KEY, record.toString())
        }
        return PinPenalty.secondsLeft(until, now)
    }

    @Synchronized private fun storedLockoutSeconds(): Int = remainingLockoutSeconds(loadPinRecord())

    @Synchronized private fun verifyPinAttempt(pin: String): Map<String, Any> {
        val rec = loadPinRecord()
            ?: return mapOf("ok" to false, "failedAttempts" to 0, "lockoutSec" to 0)

        val currentLock = remainingLockoutSeconds(rec)
        if (currentLock > 0) {
            return mapOf(
                "ok" to false,
                "failedAttempts" to rec.optInt("fails", 0),
                "lockoutSec" to currentLock
            )
        }

        if (!VALID_PIN_RE.matches(pin)) {
            return mapOf(
                "ok" to false,
                "failedAttempts" to rec.optInt("fails", 0),
                "lockoutSec" to 0
            )
        }

        return try {
            val iter = rec.optInt("iter", PBKDF2_ITERATIONS).coerceAtLeast(100_000)
            val salt = Base64.decode(rec.getString("salt"), Base64.NO_WRAP)
            val expected = Base64.decode(rec.getString("hash"), Base64.NO_WRAP)
            val actual = derivePinHash(pin, salt, iter)
            val matched = MessageDigest.isEqual(expected, actual)
            actual.fill(0)
            expected.fill(0)
            salt.fill(0)

            if (matched) {
                if (rec.optInt("fails", 0) != 0 || rec.optLong("lockUntil", 0L) != 0L) {
                    rec.put("fails", 0)
                    rec.put("lockUntil", 0L)
                    saveEncryptedEntry(PIN_KEY_ALIAS, PIN_PREFS, PIN_RECORD_KEY, rec.toString())
                }
                mapOf("ok" to true, "failedAttempts" to 0, "lockoutSec" to 0)
            } else {
                val fails = rec.optInt("fails", 0) + 1
                val penaltyMs = PinPenalty.delayMillis(fails)
                val until = if (penaltyMs > 0L) android.os.SystemClock.elapsedRealtime() + penaltyMs else 0L
                rec.put("fails", fails)
                rec.put("bootEpoch", bootEpoch())
                rec.put("lockUntil", until)
                saveEncryptedEntry(PIN_KEY_ALIAS, PIN_PREFS, PIN_RECORD_KEY, rec.toString())
                mapOf(
                    "ok" to false,
                    "failedAttempts" to fails,
                    "lockoutSec" to ((penaltyMs + 999L) / 1000L).toInt()
                )
            }
        } catch (_: Exception) {
            mapOf("ok" to false, "failedAttempts" to 0, "lockoutSec" to 0)
        }
    }

    @Synchronized private fun resetPinLockoutAfterBiometric() {
        try {
            val rec = loadPinRecord() ?: return
            if (rec.optInt("fails", 0) != 0 || rec.optLong("lockUntil", 0L) != 0L) {
                rec.put("fails", 0)
                rec.put("lockUntil", 0L)
                saveEncryptedEntry(PIN_KEY_ALIAS, PIN_PREFS, PIN_RECORD_KEY, rec.toString())
            }
        } catch (_: Exception) {
        }
    }

    private fun promptBiometric(
        title: String,
        subtitle: String,
        negativeText: String,
        result: MethodChannel.Result
    ) {
        biometricInFlight = true
        var replied = false

        fun replyOnce(ok: Boolean) {
            if (!replied) {
                replied = true
                biometricInFlight = false
                result.success(ok)
            }
        }

        try {
            val executor = ContextCompat.getMainExecutor(this)
            val prompt = BiometricPrompt(
                this,
                executor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(
                        authResult: BiometricPrompt.AuthenticationResult
                    ) {
                        super.onAuthenticationSucceeded(authResult)
                        resetPinLockoutAfterBiometric()
                        replyOnce(true)
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        super.onAuthenticationError(errorCode, errString)
                        replyOnce(false)
                    }
                }
            )
            val info = BiometricPrompt.PromptInfo.Builder()
                .setTitle(title)
                .setSubtitle(subtitle)
                .setNegativeButtonText(negativeText)
                .setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_STRONG
                )
                .setConfirmationRequired(false)
                .build()
            prompt.authenticate(info)
        } catch (_: Exception) {
            replyOnce(false)
        }
    }

    // ---------------- ANDROID KEYSTORE AES-256-GCM HELPERS ----------------

    private fun stripCtl(input: String): String {
        return input.replace("\r", "").replace("\n", "").replace("\u0000", "").trim()
    }

    private fun isTrustedMosUrl(rawUrl: String): Boolean {
        return try {
            val uri = Uri.parse(rawUrl)
            val scheme = uri.scheme?.lowercase() ?: return false
            val host = uri.host?.lowercase() ?: return false
            scheme == "https" && host == "school.mos.ru" && uri.userInfo == null && uri.port in listOf(-1,443)
        } catch (_: Exception) {
            false
        }
    }

    private fun getOrCreateSecretKey(alias: String): SecretKey {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = ks.getEntry(alias, null) as? KeyStore.SecretKeyEntry
        if (existing != null) {
            return existing.secretKey
        }
        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            ANDROID_KEYSTORE
        )
        val spec = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()
        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }

    private fun saveEncryptedEntry(
        keyAlias: String,
        prefsName: String,
        entryKey: String,
        plaintext: String
    ) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        val key = getOrCreateSecretKey(keyAlias)
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val iv = cipher.iv
        val ciphertext = cipher.doFinal(plaintext.toByteArray(Charsets.UTF_8))
        val encoded = Base64.encodeToString(iv, Base64.NO_WRAP) +
            ":" +
            Base64.encodeToString(ciphertext, Base64.NO_WRAP)
        val prefs = applicationContext.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        check(prefs.edit().putString(entryKey, encoded).commit())
    }

    private fun loadEncryptedEntry(keyAlias: String, prefsName: String, entryKey: String) =
        readEntry(applicationContext, keyAlias, prefsName, entryKey)

    private fun deleteEncryptedEntry(prefsName: String, entryKey: String) {
        val prefs = applicationContext.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        check(prefs.edit().remove(entryKey).commit())
    }

    private fun resetKeystoreKey(alias: String) {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        if (ks.containsAlias(alias)) ks.deleteEntry(alias)
    }

    private fun saveBytesToDownloads(
        bytes: ByteArray,
        fileName: String,
        mimeType: String,
        openAfter: Boolean,
        shareAfter: Boolean = false,
        subDir: String = ""
    ): Map<String, Any?> {
        val out = HashMap<String, Any?>()
        val cleanSub = if (subDir.isNotEmpty() && SAFE_SUBDIR_RE.matches(subDir) && !subDir.contains("..")) {
            subDir
        } else {
            ""
        }
        val relFolder = if (cleanSub.isNotEmpty()) "МЭШап/$cleanSub" else "МЭШап"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$relFolder")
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
            out["localPath"] = uri.toString()
            out["displayPath"] = "Загрузки/$relFolder/$fileName"
            out["opened"] = false
            out["shared"] = false

            if (shareAfter) {
                try {
                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                        type = mimeType
                        putExtra(Intent.EXTRA_STREAM, uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    val chooser = Intent.createChooser(sendIntent, fileName).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(chooser)
                    out["shared"] = true
                } catch (_: Exception) {
                    out["shared"] = false
                }
            } else if (openAfter) {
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
            val baseDir = File(cacheDir, "meshup_downloads")
            val dir = if (cleanSub.isNotEmpty()) File(baseDir, cleanSub) else baseDir
            if (!dir.exists()) dir.mkdirs()
            val file = File(dir, fileName)
            FileOutputStream(file).use { it.write(bytes) }
            out["localPath"] = file.absolutePath
            out["displayPath"] = file.absolutePath
            out["opened"] = false
            out["shared"] = false
            return out
        }
    }

    // Use the identical URI for granting and revoking, without any sensitive display-name query.
    private fun privatePinUri(file: File): Uri =
        androidx.core.content.FileProvider.getUriForFile(this, "$packageName.updates", file)

    private fun tryOpenSavedFile(rawUri: String, mimeType: String): Boolean {
        if (rawUri.isBlank()) return false
        return try {
            if (!rawUri.startsWith("content://media/")) return false
            val uri = Uri.parse(rawUri)
            // Confirm file still exists in MediaStore before launching viewer.
            val pfd = applicationContext.contentResolver.openFileDescriptor(uri, "r") ?: return false
            val size = pfd.statSize
            pfd.close()
            if (size <= 0L) return false
            val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(viewIntent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun readUriCapped(uri: Uri, maxBytes: Int): ByteArray {
        val scheme = uri.scheme?.lowercase() ?: throw IllegalArgumentException("Invalid URI")
        if (scheme != "content") throw IllegalArgumentException("Only content:// URIs allowed")
        val input = applicationContext.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Cannot open selected file")
        input.use { stream ->
            val out = java.io.ByteArrayOutputStream()
            val buf = ByteArray(8192)
            var total = 0
            while (true) {
                val n = stream.read(buf)
                if (n < 0) break
                total += n
                if (total > maxBytes) {
                    throw IllegalArgumentException("Файл слишком большой (макс. 2 МБ)")
                }
                out.write(buf, 0, n)
            }
            return out.toByteArray()
        }
    }

    private fun resolveDisplayName(uri: Uri): String? {
        return try {
            applicationContext.contentResolver.query(
                uri,
                arrayOf(android.provider.OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
    }
}
