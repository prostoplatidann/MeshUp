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
 * only after a manual grant for this pupil and this node in the current process. The user can also
 * push the current schedule explicitly from Settings -> «Браслет МЭШап».
 *
 * Signature note: Mi Fitness verifies that the APK certificate matches the
 * certificate of the watch quick-app (rpk). Both must be signed with the same
 * release key, otherwise every call fails with SignatureVerifyFailedException.
 */
class WatchSyncBridge private constructor(context: Context) {
    companion object {
        // A single gate across Activity recreation; no SDK initialization just to revoke.
        private val gate = WatchShareGate()
        private var instance: WatchSyncBridge? = null
        @Synchronized fun shared(context: Context): WatchSyncBridge =
            instance ?: WatchSyncBridge(context.applicationContext).also { instance = it }
        private var legacyClean = false
        fun eraseLegacy(context: Context): Boolean {
            val p = context.getSharedPreferences("meshup_watch_sync", Context.MODE_PRIVATE)
            legacyClean = p.all.isEmpty() || p.edit().clear().commit()
            if (!legacyClean) stopSharing()
            return legacyClean
        }
        fun session(raw: String?) {
            val owner = runCatching {
                val s = JSONObject(requireNotNull(raw))
                val profile = s.getLong("profileId")
                val pupil = s.getLong("studentId")
                val guid = s.getString("personGuid")
                require(profile > 0 && pupil > 0 && guid.isNotBlank() && !s.optBoolean("isDemo"))
                require(s.optBoolean("diaryCookiesOnly") && s.optString("token").isNotBlank())
                "$profile:$pupil:$guid"
            }.getOrNull()
            if (gate.ticket(owner) < 0) instance?.clearStatus()
            gate.session(owner)
        }
        fun stopSharing() { gate.stop(); instance?.clearStatus() }
        const val ENTRY_ROUTE = "/pages/list"
        private const val CONNECT_TIMEOUT_MS = 10_000L
        private const val MAX_PAYLOAD_BYTES = 256 * 1024
        private const val NEED_REPLY_THROTTLE_MS = 2_000L
    }

    private val appContext = context.applicationContext
    private var deviceName = ""
    private var grantedBySdk = false
    private var updatedAt = 0L
    private var sentAt = 0L
    private var ackAt = 0L
    private var lastResult = ""
    private var lastError = ""
    @Volatile private var activeTicket = -1L
    private fun clearStatus() {
        activeTicket = -1L
        deviceName = ""; grantedBySdk = false; updatedAt = 0; sentAt = 0; ackAt = 0
        lastResult = ""; lastError = ""
        val old = listenerNodeId
        listenerNodeId = null; currentNodeId = null
        if (old != null) runCatching { messageApi?.removeListener(old) }
    }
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


    private var connectRunning = false
    private val pendingConnects = ArrayDeque<ConnectRequest>()

    private data class ConnectRequest(
        val launchApp: Boolean,
        val askPermission: Boolean,
        val expectedNode: String?,
        val callback: (String?, String?) -> Unit
    )

    private val messageListener = OnMessageReceivedListener { nodeId, data ->
        // SDK callbacks may arrive late. Keep the ticket from receipt, not from dispatch.
        val ticket = activeTicket
        if (data.size <= 1024) main.post {
            if (gate.read(ticket, nodeId) != null && nodeId == listenerNodeId && nodeId == currentNodeId) {
                when (runCatching { JSONObject(String(data, StandardCharsets.UTF_8)).optString("type") }.getOrNull()) {
                    "need_schedule" -> {
                        val now = System.currentTimeMillis()
                        if (now - lastNeedReplyAt >= NEED_REPLY_THROTTLE_MS) {
                            lastNeedReplyAt = now
                            sendPayloadToNode(nodeId, ticket, null)
                        }
                    }
                    "schedule_ack" -> {
                        NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_ACK)
                        ackAt = System.currentTimeMillis(); lastResult = "ack"; lastError = ""
                    }
                }
            }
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
        val payload = gate.read(activeTicket, currentNodeId)
        val result = HashMap<String, Any?>()
        result["ok"] = true
        result["available"] = nodeApi != null && authApi != null && messageApi != null
        result["connected"] = currentNodeId != null
        result["listenerRegistered"] = listenerNodeId != null && listenerNodeId == currentNodeId
        result["nodeId"] = currentNodeId ?: ""
        result["device"] = deviceName
        result["permissionGranted"] = grantedBySdk
        result["hasPayload"] = !payload.isNullOrBlank()
        result["payloadBytes"] = payload?.toByteArray(StandardCharsets.UTF_8)?.size ?: 0
        result["payloadUpdatedAt"] = updatedAt
        result["lastSentAt"] = sentAt
        result["lastAckAt"] = ackAt
        result["lastResult"] = lastResult
        result["lastError"] = lastError
        result["entryRoute"] = ENTRY_ROUTE
        return result
    }

    private fun validated(raw: String?): String? {
        val text = raw?.trim() ?: return null
        if (text.isEmpty() || text.length > MAX_PAYLOAD_BYTES ||
            text.toByteArray(StandardCharsets.UTF_8).size > MAX_PAYLOAD_BYTES) return null
        return text.takeIf { runCatching { JSONObject(it).optJSONArray("days") != null }.getOrDefault(false) }
    }

    fun cachePayload(raw: String?, owner: String?): Map<String, Any?> {
        val ticket = if (legacyClean) gate.ticket(owner) else -1
        val node = currentNodeId ?: return failure("Передача не включена")
        val previous = gate.read(ticket, node) ?: return failure("Передача не включена")
        val payload = validated(raw) ?: return failure("Некорректное расписание")
        val changed = JSONObject(previous).getJSONArray("days").toString() !=
            JSONObject(payload).getJSONArray("days").toString()
        if (!gate.refresh(ticket, payload)) return failure("Профиль изменился")
        updatedAt = System.currentTimeMillis()
        if (changed && listenerNodeId == node) sendPayloadToNode(node, ticket, null)
        return mapOf("ok" to true, "changed" to changed)
    }

    fun sendSchedule(raw: String?, owner: String?, confirmedNode: String?,
                     callback: (Map<String, Any?>) -> Unit) {
        val ticket = if (legacyClean) gate.ticket(owner) else -1
        val payload = validated(raw)
        if (ticket < 0 || confirmedNode.isNullOrBlank() || payload == null) {
            callback(failure("Проверьте профиль и выбранный браслет")); return
        }
        NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_SEND)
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
            if (gate.current(ticket)) {
                lastResult = if (ok) "sent" else "error"
                lastError = if (ok) "" else message
            }
            val bytes = payload.toByteArray(StandardCharsets.UTF_8).size
            val res = HashMap<String, Any?>()
            res["ok"] = ok
            res["message"] = message
            res["bytes"] = bytes
            res["device"] = deviceName
            res["permissionGranted"] = grantedBySdk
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

        enqueueConnect(launchApp = true, askPermission = true, expectedNode = confirmedNode) { nodeId, error ->
            if (nodeId == null) {
                if (error == signatureMessage()) NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_SIGNATURE)
                finish(false, error ?: "Не удалось найти браслет")
                return@enqueueConnect
            }
            if (finished || !grantedBySdk || !gate.approve(ticket, confirmedNode, nodeId, payload)) {
                finish(false, "Сеанс или браслет изменились. Подтвердите отправку заново.")
                return@enqueueConnect
            }
            activeTicket = ticket; updatedAt = System.currentTimeMillis()
            sendPayloadToNode(nodeId, ticket) { ok, sendError ->
                if (ok) {
                    finish(true, "Расписание отправлено на браслет")
                } else {
                    if (gate.current(ticket)) stopSharing()
                    finish(
                        false,
                        sendError
                            ?: "Не удалось отправить расписание. Проверьте, что на браслете установлена версия 0.5.0+."
                    )
                }
            }
        }
    }

    private fun enqueueConnect(
        launchApp: Boolean,
        askPermission: Boolean,
        expectedNode: String? = null,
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
            pendingConnects.add(ConnectRequest(launchApp, askPermission, expectedNode, callback))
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
            connectOnce(next.launchApp, next.askPermission, next.expectedNode) { nodeId, error ->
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
        expectedNode: String?,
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
                        if (nodes == null || nodes.size != 1) {
                            stopSharing()
                            NativeDiagnostics.record(NativeDiagnostic.WATCH_SYNC_NO_DEVICE)
                            currentNodeId = null
                            listenerNodeId = null
                            deviceName = ""; grantedBySdk = false
                            done(
                                null,
                                "Для передачи подключите ровно один браслет к Mi Fitness."
                            )
                            return@addOnSuccessListener
                        }
                        val node: Node = nodes[0]
                        if (expectedNode != null && expectedNode != node.id) {
                            stopSharing()
                            done(null, "Подключён другой браслет. Подтвердите его отдельно.")
                            return@addOnSuccessListener
                        }
                        if (currentNodeId != null && currentNodeId != node.id) stopSharing()
                        currentNodeId = node.id
                        deviceName = node.name.orEmpty()
                        aApi.checkPermissions(node.id, arrayOf(Permission.DEVICE_MANAGER))
                            .addOnSuccessListener { results ->
                                val granted =
                                    results != null && results.isNotEmpty() && results[0]
                                grantedBySdk = granted
                                if (!granted) {
                                    gate.stop(); activeTicket = -1L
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
                                    done(null, "Подтвердите разрешение в Mi Fitness и нажмите «Отправить» ещё раз.")
                                    return@addOnSuccessListener
                                }
                                afterPermission(node.id, launchApp, ::done)
                            }
                            .addOnFailureListener { e ->
                                stopSharing()
                                done(null, friendlyError(e))
                            }
                    } catch (e: Throwable) {
                        done(null, friendlyError(e))
                    }
                }
                .addOnFailureListener { e ->
                    stopSharing()
                    done(null, friendlyError(e))
                }
        } catch (e: Throwable) {
            stopSharing()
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
        ticket: Long,
        callback: ((Boolean, String?) -> Unit)?
    ) {
        val api = messageApi
        if (api == null) {
            callback?.invoke(false, "Служба сообщений Wearable недоступна")
            return
        }
        val payload = gate.read(ticket, nodeId)
        if (payload == null || nodeId != currentNodeId || nodeId != listenerNodeId || !grantedBySdk) {
            callback?.invoke(false, "Передача не разрешена"); return
        }
        try {
            api.sendMessage(nodeId, payload.toByteArray(StandardCharsets.UTF_8))
                .addOnSuccessListener {
                    if (gate.read(ticket, nodeId) != null) {
                        sentAt = System.currentTimeMillis(); lastResult = "sent"; lastError = ""
                        callback?.invoke(true, null)
                    } else callback?.invoke(false, "Сеанс изменился")
                }
                .addOnFailureListener { e ->
                    val msg = friendlyError(e)
                    if (gate.current(ticket)) { lastResult = "error"; lastError = msg }
                    callback?.invoke(false, msg)
                }
        } catch (e: Throwable) {
            callback?.invoke(false, friendlyError(e))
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
        return "Ошибка связи с браслетом. Проверьте подключение в Mi Fitness."
    }
}
