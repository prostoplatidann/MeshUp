package ru.meshup.meshup_app

import android.content.ContentValues
import android.content.Context
import android.content.Intent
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
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "ru.meshup/native"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "ru.meshup.session_master_key.v1"
        private const val VAULT_PREFS = "meshup_secure_vault"
        private const val VAULT_SESSION_KEY = "enc_session_v1"
        private const val GCM_TAG_BITS = 128

        private val SAFE_COOKIE_NAME = Regex("^[A-Za-z0-9_.-]{1,64}$")
        private val TRUSTED_COOKIE_HOSTS = listOf(
            "https://school.mos.ru",
            "https://dnevnik.mos.ru",
            "https://uchebnik.mos.ru"
        )
        private val DEFAULT_READ_COOKIE_URLS = listOf(
            "https://school.mos.ru/",
            "https://school.mos.ru/diary/",
            "https://school.mos.ru/api/",
            "https://dnevnik.mos.ru/",
            "https://uchebnik.mos.ru/",
            "https://mos.ru/",
            "https://login.mos.ru/"
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveSecureSession" -> {
                    val payload = call.argument<String>("payload") ?: ""
                    try {
                        if (payload.isBlank()) {
                            deleteEncryptedSession()
                        } else {
                            saveEncryptedSession(payload)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("VAULT_WRITE_ERR", "Secure storage write failed", null)
                    }
                }

                "loadSecureSession" -> {
                    try {
                        result.success(loadEncryptedSession())
                    } catch (_: Exception) {
                        deleteEncryptedSession()
                        result.success(null)
                    }
                }

                "deleteSecureSession" -> {
                    try {
                        deleteEncryptedSession()
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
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
                                val httpOnly = if (name.contains("token", ignoreCase = true) ||
                                    name.contains("session", ignoreCase = true)
                                ) "; HttpOnly" else ""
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
                        try {
                            WebStorage.getInstance().deleteAllData()
                        } catch (_: Exception) {
                        }
                        try {
                            File(cacheDir, "WebView").deleteRecursively()
                        } catch (_: Exception) {
                        }
                        val cm = CookieManager.getInstance()
                        cm.removeSessionCookies(null)
                        cm.removeAllCookies { _ ->
                            cm.flush()
                            result.success(true)
                        }
                    } catch (_: Exception) {
                        result.error("COOKIE_CLEAR_ERR", "Cookie clear failed", null)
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

    private fun stripCtl(input: String): String {
        return input.replace("\r", "").replace("\n", "").replace("\u0000", "").trim()
    }

    private fun isTrustedMosUrl(rawUrl: String): Boolean {
        return try {
            val uri = Uri.parse(rawUrl)
            val scheme = uri.scheme?.lowercase() ?: return false
            val host = uri.host?.lowercase() ?: return false
            scheme == "https" && (host == "mos.ru" || host.endsWith(".mos.ru"))
        } catch (_: Exception) {
            false
        }
    }

    private fun getOrCreateSecretKey(): SecretKey {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = ks.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry
        if (existing != null) {
            return existing.secretKey
        }
        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            ANDROID_KEYSTORE
        )
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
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

    private fun saveEncryptedSession(plaintext: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        val key = try {
            getOrCreateSecretKey()
        } catch (_: Exception) {
            resetKeystoreKey()
            getOrCreateSecretKey()
        }
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val iv = cipher.iv
        val ciphertext = cipher.doFinal(plaintext.toByteArray(Charsets.UTF_8))
        val encoded = Base64.encodeToString(iv, Base64.NO_WRAP) +
            ":" +
            Base64.encodeToString(ciphertext, Base64.NO_WRAP)
        val prefs = applicationContext.getSharedPreferences(VAULT_PREFS, Context.MODE_PRIVATE)
        prefs.edit().putString(VAULT_SESSION_KEY, encoded).commit()
    }

    private fun loadEncryptedSession(): String? {
        val prefs = applicationContext.getSharedPreferences(VAULT_PREFS, Context.MODE_PRIVATE)
        val stored = prefs.getString(VAULT_SESSION_KEY, null) ?: return null
        val sep = stored.indexOf(':')
        if (sep <= 0 || sep >= stored.length - 1) return null
        val iv = Base64.decode(stored.substring(0, sep), Base64.NO_WRAP)
        val ciphertext = Base64.decode(stored.substring(sep + 1), Base64.NO_WRAP)
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val entry = ks.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry ?: return null
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, entry.secretKey, GCMParameterSpec(GCM_TAG_BITS, iv))
        val plainBytes = cipher.doFinal(ciphertext)
        return String(plainBytes, Charsets.UTF_8)
    }

    private fun deleteEncryptedSession() {
        val prefs = applicationContext.getSharedPreferences(VAULT_PREFS, Context.MODE_PRIVATE)
        prefs.edit().remove(VAULT_SESSION_KEY).commit()
    }

    private fun resetKeystoreKey() {
        try {
            val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
            if (ks.containsAlias(KEY_ALIAS)) {
                ks.deleteEntry(KEY_ALIAS)
            }
        } catch (_: Exception) {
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
