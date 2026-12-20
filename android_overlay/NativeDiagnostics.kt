package ru.meshup.meshup_app

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

internal enum class NativeDiagnostic(val code: String) {
    APK_INVALID("update.apk.invalid"),
    APK_VERIFIED("update.apk.verified"),
    APK_INSTALLER_OPEN("update.apk.installer_open"),
    APK_INSTALLER_ERROR("update.apk.installer_error"),
    WATCH_RPK_PREPARE("watch.rpk.prepare"),
    WATCH_RPK_INVALID("watch.rpk.invalid"),
    WATCH_RPK_INSTALLER_OPEN("watch.rpk.installer_open"),
    WATCH_RPK_INSTALLER_ERROR("watch.rpk.installer_error"),
    WATCH_BLUETOOTH_NO_DEVICE("watch.bluetooth.no_device"),
    WATCH_BLUETOOTH_PERMISSION("watch.bluetooth.permission_required"),
    WATCH_BLUETOOTH_OPEN("watch.bluetooth.open"),
    WATCH_BLUETOOTH_CONNECTED("watch.bluetooth.connected"),
    WATCH_BLUETOOTH_REUSED("watch.bluetooth.reused"),
    WATCH_BLUETOOTH_TIMEOUT("watch.bluetooth.timeout"),
    WATCH_BLUETOOTH_CONNECT_ERROR("watch.bluetooth.connect_error"),
    WATCH_BLUETOOTH_LE_CONNECT_ERROR("watch.bluetooth.le_connect_error"),
    WATCH_BLUETOOTH_READ_ERROR("watch.bluetooth.read_error"),
    WATCH_BLUETOOTH_WRITE_ERROR("watch.bluetooth.write_error"),
    WATCH_BLUETOOTH_PEER_CLOSED("watch.bluetooth.peer_closed"),
    WATCH_BLUETOOTH_CLOSE_ERROR("watch.bluetooth.close_error"),
    WATCH_SYNC_SEND("watch.sync.send"),
    WATCH_SYNC_SENT("watch.sync.sent"),
    WATCH_SYNC_NO_DEVICE("watch.sync.no_device"),
    WATCH_SYNC_INVALID_PAYLOAD("watch.sync.invalid_payload"),
    WATCH_SYNC_UNAVAILABLE("watch.sync.unavailable"),
    WATCH_SYNC_PERMISSION("watch.sync.permission"),
    WATCH_SYNC_SIGNATURE("watch.sync.signature"),
    WATCH_SYNC_ACK("watch.sync.ack"),
    WATCH_SYNC_DIRECT_SEND("watch.sync.direct_send"),
    WATCH_SYNC_DIRECT_TIMEOUT("watch.sync.direct_timeout"),
    WATCH_SYNC_DIRECT_ACK("watch.sync.direct_ack"),
    WATCH_SYNC_DIRECT_ERROR("watch.sync.direct_error"),
    WATCH_SYNC_DIRECT_WRITTEN("watch.sync.direct_written"),
    WATCH_SYNC_DIRECT_UNCONFIRMED("watch.sync.direct_unconfirmed"),
    WATCH_SYNC_ERROR("watch.sync.error"),
}

internal object NativeDiagnostics {
    private val main = Handler(Looper.getMainLooper())

    private class Subscription(val sink: EventChannel.EventSink)

    @Volatile
    private var active: Subscription? = null

    fun record(event: NativeDiagnostic) {
        val subscription = active ?: return
        main.post {
            if (active === subscription) subscription.sink.success(event.code)
        }
    }

    class Binding(messenger: BinaryMessenger) : EventChannel.StreamHandler {
        private val channel = EventChannel(messenger, "meshup/diagnostics")
        private var subscription: Subscription? = null

        init {
            channel.setStreamHandler(this)
        }

        override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
            val next = Subscription(events)
            subscription = next
            active = next
        }

        override fun onCancel(arguments: Any?) {
            if (active === subscription) active = null
            subscription = null
        }

        fun dispose() {
            onCancel(null)
            channel.setStreamHandler(null)
        }
    }
}
