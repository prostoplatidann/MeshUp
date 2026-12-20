package ru.meshup.meshup_app

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.xiaomi.xms.wearable.Wearable
import com.xiaomi.xms.wearable.auth.AuthApi
import com.xiaomi.xms.wearable.auth.Permission
import com.xiaomi.xms.wearable.message.MessageApi
import com.xiaomi.xms.wearable.message.OnMessageReceivedListener
import com.xiaomi.xms.wearable.node.Node
import com.xiaomi.xms.wearable.node.NodeApi
import org.json.JSONObject
import java.nio.charset.StandardCharsets
import java.util.ArrayDeque
import java.util.Locale

/**
 * Phone side of the Band 10 quick-app bridge (Xiaomi Wearable interconnect).
 *
 * The watch sends `{"type":"need_schedule"}` when it opens; this bridge answers
 * with the last schedule payload cached by the Flutter app. The user can also
 * push the current schedule explicitly from Settings -> «Браслет МЭШап».
 *
 * Signature note: Mi Fitness verifies that the APK certificate matches the
 * certificate of the watch quick-app (rpk). Both must be signed with the same
 * release key, otherwise every call fails with SignatureVerifyFailedException.
 */
class WatchSyncBridge(context: Context) {
    companion object {
        private const val PREFS = "meshup_watch_sync"
        private const val KEY_PAYLOAD = "schedule_payload_v1"
        private const val KEY_UPDATED_AT = "payload_updated_at"
        private const val KEY_LAST_SENT_AT = "last_sent_at"
        private const val KEY_LAST_ACK_AT = "last_ack_at"
        private const val KEY_LAST_RESULT = "last_result"
        private const val KEY_LAST_ERROR = "last_error"
        private const val KEY_DEVICE = "device_name"
        private const val KEY_PERMISSION = "permission_granted"
        const val ENTRY_ROUTE = "/pages/list"
        private const val CONNECT_TIMEOUT_MS = 10_000L
        private const val MAX_PAYLOAD_BYTES = 256 * 1024
        private const val NEED_REPLY_THROTTLE_MS = 2_000L
        private const val PRIME_THROTTLE_MS = 5_000L
    }

    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val main = Handler(Looper.getMainLooper())

    private val nodeApi: NodeApi? = try {
        Wearable.getNodeApi(appContext)
    } catch (_: Throwable) {
        null
    }
    private val authApi: AuthApi? = try {
        Wearable.getAuthApi(appContext)
    } catch (_: Throwable) {
        null
    }
    private val messageApi: MessageApi? = try {
        Wearable.getMessageApi(appContext)
    } catch (_: Throwable) {
        null
    }

    @Volatile
    private var currentNodeId: String? = null

    @Volatile
    private var listenerNodeId: String? = null

    @Volatile
    private var registrationInFlight = false

    @Volatile
    private var lastNeedReplyAt = 0L

    @Volatile
    private var lastPrimeAt = 0L

    private var connectRunning = false
    private val pendingConnects = ArrayDeque<ConnectRequest>()

    private data class ConnectRequest(
        val launchApp: Boolean,
        val askPermission: Boolean,
        val callback: (String?, String?) -> Unit
    )

    private val messageListener = OnMessageReceivedListener { nodeId, data ->
        try {
            val text = String(data, StandardCharsets.UTF_8)
            val obj = JSONObject(text)
            when (obj.optString("type")) {
                "need_schedule" -> {
                    val now = System.currentTimeMillis()
                    if (now - lastNeedReplyAt >= NEED_REPLY_THROTTLE_MS) {
                        lastNeedReplyAt = now
                        main.post { replyWithStoredPayload(nodeId) }
                    }
                }
                "schedule_ack" -> {
                    NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_ACK)
                    prefs.edit()
                        .putLong(KEY_LAST_ACK_AT, System.currentTimeMillis())
                        .putString(KEY_LAST_RESULT, "ack")
                        .putString(KEY_LAST_ERROR, "")
                        .apply()
                }
            }
        } catch (_: Throwable) {
            // Ignore malformed frames from the watch.
        }
    }

    fun refreshStatus(callback: (Map<String, Any?>) -> Unit) {
        // A manual refresh must re-query Mi Fitness even for a cached node.
        enqueueConnect(launchApp = false, askPermission = false) { _, error ->
            val snapshot = status().toMutableMap()
            if (error != null) {
                snapshot["lastError"] = error
                snapshot["listenerRegistered"] = false
            }
            callback(snapshot)
        }
    }

    fun status(): Map<String, Any?> {
        val payload = prefs.getString(KEY_PAYLOAD, null)
        val result = HashMap<String, Any?>()
        result["ok"] = true
        result["available"] = nodeApi != null && authApi != null && messageApi != null
        result["connected"] = currentNodeId != null
        result["listenerRegistered"] = listenerNodeId != null && listenerNodeId == currentNodeId
        result["nodeId"] = currentNodeId ?: ""
        result["device"] = prefs.getString(KEY_DEVICE, "") ?: ""
        result["permissionGranted"] = prefs.getBoolean(KEY_PERMISSION, false)
        result["hasPayload"] = !payload.isNullOrBlank()
        result["payloadBytes"] = payload?.toByteArray(StandardCharsets.UTF_8)?.size ?: 0
        result["payloadUpdatedAt"] = prefs.getLong(KEY_UPDATED_AT, 0L)
        result["lastSentAt"] = prefs.getLong(KEY_LAST_SENT_AT, 0L)
        result["lastAckAt"] = prefs.getLong(KEY_LAST_ACK_AT, 0L)
        result["lastResult"] = prefs.getString(KEY_LAST_RESULT, "") ?: ""
        result["lastError"] = prefs.getString(KEY_LAST_ERROR, "") ?: ""
        result["entryRoute"] = ENTRY_ROUTE
        return result
    }

    fun cachePayload(raw: String?): Map<String, Any?> = cachePayloadInternal(raw, push = true)

    private fun cachePayloadInternal(raw: String?, push: Boolean): Map<String, Any?> {
        val payload = raw?.trim().orEmpty()
        if (payload.isEmpty()) return failure("Пустое расписание")
        val bytes = payload.toByteArray(StandardCharsets.UTF_8)
        if (bytes.size > MAX_PAYLOAD_BYTES) {
            return failure("Слишком большой пакет расписания (${bytes.size} байт)")
        }
        val obj = try {
            JSONObject(payload)
        } catch (_: Throwable) {
            return failure("Повреждённый JSON расписания")
        }
        val newDays = obj.optJSONArray("days") ?: return failure("В пакете нет поля days")

        val old = prefs.getString(KEY_PAYLOAD, null)
        val daysChanged = try {
            val oldDays = if (old.isNullOrBlank()) null else JSONObject(old).optJSONArray("days")
            oldDays == null || oldDays.toString() != newDays.toString()
        } catch (_: Throwable) {
            true
        }
        prefs.edit()
            .putString(KEY_PAYLOAD, payload)
            .putLong(KEY_UPDATED_AT, System.currentTimeMillis())
            .apply()
        if (daysChanged) {
            prefs.edit().putString(KEY_LAST_RESULT, "cached").apply()
        }

        val nodeId = currentNodeId
        if (push && daysChanged && nodeId != null && listenerNodeId == nodeId) {
            sendPayloadToNode(nodeId, payload, null)
        }
        primeConnection()

        val result = HashMap<String, Any?>()
        result["ok"] = true
        result["message"] = "Расписание сохранено для браслета"
        result["bytes"] = bytes.size
        result["changed"] = daysChanged
        result["hasPayload"] = true
        return result
    }

    fun sendSchedule(raw: String?, callback: (Map<String, Any?>) -> Unit) {
        NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_SEND)
        if (raw != null && raw.isNotBlank()) {
            val saved = cachePayloadInternal(raw, push = false)
            if (saved["ok"] != true) {
                NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_INVALID_PAYLOAD)
                NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_ERROR)
                callback(saved)
                return
            }
        }
        val payload = prefs.getString(KEY_PAYLOAD, null)
        if (payload.isNullOrBlank()) {
            NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_INVALID_PAYLOAD)
            NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_ERROR)
            callback(failure("Расписание ещё не собрано: откройте дневник и обновитесь"))
            return
        }
        if (nodeApi == null || authApi == null || messageApi == null) {
            NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_UNAVAILABLE)
            NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_ERROR)
            callback(
                failure(
                    "Служба Xiaomi Wearable недоступна. Проверьте, что установлен Mi Fitness и приложение «МЭШап» — release-сборка."
                )
            )
            return
        }

        var finished = false
        var timeout: Runnable? = null

        fun finish(ok: Boolean, message: String) {
            if (finished) return
            finished = true
            NativeDiagnostics.record(if (ok) NativeDiagnostic.WATCH_SYNC_SENT else NativeDiagnostic.WATCH_SYNC_ERROR)
            timeout?.let { main.removeCallbacks(it) }
            prefs.edit()
                .putString(KEY_LAST_RESULT, if (ok) "sent" else "error")
                .putString(KEY_LAST_ERROR, if (ok) "" else message)
                .apply()
            val bytes = payload.toByteArray(StandardCharsets.UTF_8).size
            val res = HashMap<String, Any?>()
            res["ok"] = ok
            res["message"] = message
            res["bytes"] = bytes
            res["device"] = prefs.getString(KEY_DEVICE, "") ?: ""
            res["permissionGranted"] = prefs.getBoolean(KEY_PERMISSION, false)
            res["hasPayload"] = true
            callback(res)
        }

        val timeoutRunnable = Runnable {
            finish(
                false,
                "Браслет не ответил за 10 секунд. Проверьте подключение в Mi Fitness и повторите отправку."
            )
        }
        timeout = timeoutRunnable
        main.postDelayed(timeoutRunnable, CONNECT_TIMEOUT_MS)

        enqueueConnect(launchApp = true, askPermission = true) { nodeId, error ->
            if (nodeId == null) {
                if (error == signatureMessage()) NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_SIGNATURE)
                finish(false, error ?: "Не удалось найти браслет")
                return@enqueueConnect
            }
            sendPayloadToNode(nodeId, payload) { ok, sendError ->
                if (ok) {
                    finish(true, "Расписание отправлено на браслет")
                } else {
                    finish(
                        false,
                        sendError
                            ?: "Не удалось отправить расписание. Проверьте, что на браслете установлена версия 0.5.0+."
                    )
                }
            }
        }
    }

    private fun replyWithStoredPayload(nodeId: String) {
        val payload = prefs.getString(KEY_PAYLOAD, null)
        if (payload.isNullOrBlank()) return
        if (currentNodeId == null) currentNodeId = nodeId
        sendPayloadToNode(nodeId, payload, null)
    }

    private fun primeConnection() {
        if (currentNodeId != null && listenerNodeId == currentNodeId) return
        val now = System.currentTimeMillis()
        if (now - lastPrimeAt < PRIME_THROTTLE_MS) return
        lastPrimeAt = now
        enqueueConnect(launchApp = false, askPermission = false) { _, _ -> }
    }

    private fun enqueueConnect(
        launchApp: Boolean,
        askPermission: Boolean,
        callback: (String?, String?) -> Unit
    ) {
        if (nodeApi == null || authApi == null || messageApi == null) {
            callback(
                null,
                "Служба Xiaomi Wearable недоступна. Проверьте, что установлен Mi Fitness"
            )
            return
        }
        main.post {
            pendingConnects.add(ConnectRequest(launchApp, askPermission, callback))
            if (!connectRunning) drainConnects()
        }
    }

    private fun drainConnects() {
        val next = pendingConnects.poll()
        if (next == null) {
            connectRunning = false
            return
        }
        connectRunning = true
        try {
            connectOnce(next.launchApp, next.askPermission) { nodeId, error ->
                try {
                    next.callback(nodeId, error)
                } catch (_: Throwable) {
                }
                main.post { drainConnects() }
            }
        } catch (e: Throwable) {
            try {
                next.callback(null, friendlyError(e))
            } catch (_: Throwable) {
            }
            main.post { drainConnects() }
        }
    }

    private fun connectOnce(
        launchApp: Boolean,
        askPermission: Boolean,
        callback: (String?, String?) -> Unit
    ) {
        val nApi = nodeApi
        val aApi = authApi
        val mApi = messageApi
        if (nApi == null || aApi == null || mApi == null) {
            callback(null, "Служба Xiaomi Wearable недоступна")
            return
        }
        var replied = false
        var connectTimeout: Runnable? = null

        fun done(nodeId: String?, error: String?) {
            if (replied) return
            replied = true
            connectTimeout?.let { main.removeCallbacks(it) }
            callback(nodeId, error)
        }

        val timeoutRunnable = Runnable {
            done(null, "Браслет не ответил за 8 секунд. Проверьте подключение в Mi Fitness.")
        }
        connectTimeout = timeoutRunnable
        main.postDelayed(timeoutRunnable, 8_000L)
        try {
            nApi.connectedNodes
                .addOnSuccessListener { nodes ->
                    try {
                        if (nodes.isNullOrEmpty()) {
                            NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_NO_DEVICE)
                            currentNodeId = null
                            listenerNodeId = null
                            prefs.edit().remove(KEY_DEVICE).remove(KEY_PERMISSION).apply()
                            done(
                                null,
                                "Mi Fitness не показывает браслет МЭШапу. Попробуй «Отправить напрямую по Bluetooth»."
                            )
                            return@addOnSuccessListener
                        }
                        val node: Node = nodes[0]
                        currentNodeId = node.id
                        prefs.edit().putString(KEY_DEVICE, node.name ?: "").apply()
                        aApi.checkPermissions(node.id, arrayOf(Permission.DEVICE_MANAGER))
                            .addOnSuccessListener { results ->
                                val granted =
                                    results != null && results.isNotEmpty() && results[0]
                                prefs.edit().putBoolean(KEY_PERMISSION, granted).apply()
                                if (!granted) {
                                    NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_PERMISSION)
                                    if (!askPermission) {
                                        done(null, "Нет разрешения на доступ к браслету")
                                        return@addOnSuccessListener
                                    }
                                    try {
                                        aApi.requestPermission(
                                            node.id,
                                            Permission.DEVICE_MANAGER
                                        )
                                            .addOnSuccessListener { }
                                            .addOnFailureListener { }
                                    } catch (_: Throwable) {
                                    }
                                }
                                afterPermission(node.id, launchApp) { nodeId, err ->
                                    if (!granted && err != null) {
                                        done(
                                            null,
                                            "Запрос доступа отправлен. Подтвердите его в Mi Fitness и нажмите «Отправить» ещё раз."
                                        )
                                    } else {
                                        done(nodeId, err)
                                    }
                                }
                            }
                            .addOnFailureListener { e ->
                                if (isSignatureError(e)) {
                                    done(null, signatureMessage())
                                } else {
                                    afterPermission(node.id, launchApp) { nodeId, err ->
                                        done(
                                            nodeId,
                                            if (nodeId == null) (err ?: friendlyError(e)) else null
                                        )
                                    }
                                }
                            }
                    } catch (e: Throwable) {
                        done(null, friendlyError(e))
                    }
                }
                .addOnFailureListener { e ->
                    done(null, friendlyError(e))
                }
        } catch (e: Throwable) {
            done(null, friendlyError(e))
        }
    }

    private fun afterPermission(
        nodeId: String,
        launchApp: Boolean,
        callback: (String?, String?) -> Unit
    ) {
        if (!launchApp) {
            registerListener(nodeId, callback)
            return
        }
        val nApi = nodeApi
        if (nApi == null) {
            callback(null, "Служба Xiaomi Wearable недоступна")
            return
        }
        try {
            nApi.launchWearApp(nodeId, ENTRY_ROUTE)
                .addOnSuccessListener {
                    registerListener(nodeId, callback)
                }
                .addOnFailureListener { e ->
                    if (isSignatureError(e)) {
                        callback(null, signatureMessage())
                    } else {
                        // The app may already be open on the watch; still try the channel.
                        registerListener(nodeId) { id, err ->
                            callback(id, err)
                        }
                    }
                }
        } catch (e: Throwable) {
            registerListener(nodeId) { id, err ->
                callback(id, err ?: friendlyError(e))
            }
        }
    }

    private fun registerListener(
        nodeId: String,
        callback: (String?, String?) -> Unit
    ) {
        val api = messageApi
        if (api == null) {
            callback(null, "Служба сообщений Wearable недоступна")
            return
        }
        if (listenerNodeId == nodeId) {
            callback(nodeId, null)
            return
        }
        if (registrationInFlight) {
            main.postDelayed({ registerListener(nodeId, callback) }, 200L)
            return
        }
        registrationInFlight = true
        val old = listenerNodeId
        if (old != null && old != nodeId) {
            try {
                api.removeListener(old)
            } catch (_: Throwable) {
            }
        }
        try {
            api.addListener(nodeId, messageListener)
                .addOnSuccessListener {
                    registrationInFlight = false
                    listenerNodeId = nodeId
                    callback(nodeId, null)
                }
                .addOnFailureListener { e ->
                    registrationInFlight = false
                    val msg = e.message.orEmpty()
                    if (msg.contains("already registered", ignoreCase = true)) {
                        listenerNodeId = nodeId
                        callback(nodeId, null)
                    } else {
                        callback(null, friendlyError(e))
                    }
                }
        } catch (e: Throwable) {
            registrationInFlight = false
            callback(null, friendlyError(e))
        }
    }

    private fun sendPayloadToNode(
        nodeId: String,
        payload: String,
        callback: ((Boolean, String?) -> Unit)?
    ) {
        val api = messageApi
        if (api == null) {
            callback?.invoke(false, "Служба сообщений Wearable недоступна")
            return
        }
        val bytes = try {
            payload.toByteArray(StandardCharsets.UTF_8)
        } catch (e: Throwable) {
            callback?.invoke(false, friendlyError(e))
            return
        }
        try {
            api.sendMessage(nodeId, bytes)
                .addOnSuccessListener {
                    prefs.edit()
                        .putLong(KEY_LAST_SENT_AT, System.currentTimeMillis())
                        .putString(KEY_LAST_RESULT, "sent")
                        .putString(KEY_LAST_ERROR, "")
                        .apply()
                    callback?.invoke(true, null)
                }
                .addOnFailureListener { e ->
                    val msg = friendlyError(e)
                    prefs.edit()
                        .putString(KEY_LAST_RESULT, "error")
                        .putString(KEY_LAST_ERROR, msg)
                        .apply()
                    callback?.invoke(false, msg)
                }
        } catch (e: Throwable) {
            val msg = friendlyError(e)
            prefs.edit()
                .putString(KEY_LAST_RESULT, "error")
                .putString(KEY_LAST_ERROR, msg)
                .apply()
            callback?.invoke(false, msg)
        }
    }

    private fun failure(message: String): Map<String, Any?> {
        val res = HashMap<String, Any?>()
        res["ok"] = false
        res["message"] = message
        return res
    }

    private fun isSignatureError(error: Throwable?): Boolean {
        var cur = error
        var depth = 0
        while (cur != null && depth < 6) {
            val name = cur.javaClass.simpleName
            val msg = cur.message.orEmpty().lowercase(Locale.ROOT)
            if (name.contains("SignatureVerify") ||
                msg.contains("fingerprint verify failed") ||
                msg.contains("signatureverifyfailed") ||
                msg.contains("signature verify") ||
                (msg.contains("signature") && (msg.contains("mismatch") || msg.contains("failed")))
            ) {
                return true
            }
            cur = cur.cause
            depth++
        }
        return false
    }

    private fun signatureMessage(): String =
        "Xiaomi Wearable сообщила об ошибке подписи. Проверьте, что релизный APK МЭШапа и установленный на браслете RPK подписаны одним сертификатом."

    private fun friendlyError(error: Throwable?): String {
        if (error == null) return "Неизвестная ошибка связи с браслетом"
        if (isSignatureError(error)) return signatureMessage()
        var cur = error
        var depth = 0
        while (cur != null && depth < 6) {
            val name = cur.javaClass.simpleName.lowercase(Locale.ROOT)
            val msg = cur.message.orEmpty()
            val low = msg.lowercase(Locale.ROOT)
            if (name.contains("appnotinstalled") ||
                low.contains("not installed") ||
                low.contains("app not found")
            ) {
                return "Приложение «МЭШап Браслет» не установлено на браслете. Установите rpk версии 0.5.0+."
            }
            if (name.contains("permissiondenied") ||
                low.contains("permission denied") ||
                low.contains("no permission") ||
                low.contains("permission")
            ) {
                return "Нет разрешения на доступ к браслету. Разрешите доступ в Mi Fitness и повторите отправку."
            }
            if (name.contains("devicedisconnected") ||
                low.contains("disconnected") ||
                low.contains("not connected")
            ) {
                return "Браслет не подключён к телефону. Проверьте подключение в Mi Fitness."
            }
            cur = cur.cause
            depth++
        }
        val raw = error.message?.trim().orEmpty().replace("\n", " ")
        val shortRaw = if (raw.length > 140) raw.substring(0, 140) + "…" else raw
        return if (shortRaw.isEmpty()) "Ошибка связи с браслетом" else "Ошибка связи с браслетом: $shortRaw"
    }
}
