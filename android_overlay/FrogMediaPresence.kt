package ru.meshup.meshup_app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import androidx.lifecycle.Lifecycle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/** Only coarse booleans and fixed diagnostic codes leave the native probe. */
internal data class FrogMediaSnapshot(
    val active: Boolean?,
    val streamActive: Boolean?,
    val mediaActive: Boolean?,
    val reason: String,
) {
    fun diagnostic() = mapOf(
        "active" to active, "streamActive" to streamActive,
        "mediaActive" to mediaActive, "reason" to reason,
    )

    companion object {
        fun unavailable(reason: String) = FrogMediaSnapshot(null, null, null, reason)

        fun combine(stream: Boolean?, media: Boolean?, supportsMedia: Boolean): FrogMediaSnapshot {
            // API 24/25 has only the stream query. On newer systems a failed query
            // is not evidence of silence: a positive reading wins, otherwise
            // both supported sources must report false to conclude inactivity.
            val availableMedia = if (supportsMedia) media else null
            val active = when {
                stream == true || availableMedia == true -> true
                !supportsMedia -> stream
                stream == false && availableMedia == false -> false
                else -> null
            }
            val reason = when (active) {
                true -> "active"
                false -> "inactive"
                null -> if (stream == null && availableMedia == null) "unavailable" else "partial"
            }
            return FrogMediaSnapshot(active, stream, availableMedia, reason)
        }
    }
}

/** Foreground snapshot only. Never identifies the media app, track or player. */
internal object FrogMediaPresence {
    private const val CHANNEL = "ru.meshup/frog_media_presence"

    private fun snapshot(current: MainActivity?): FrogMediaSnapshot {
        // Clear all measurements outside the foreground. No background listeners,
        // retained readings, feedback to the player, or logging.
        if (current == null || current.isFinishing || current.isDestroyed) {
            return FrogMediaSnapshot.unavailable("host_unavailable")
        }
        if (current.lifecycle.currentState != Lifecycle.State.RESUMED) {
            return FrogMediaSnapshot.unavailable("not_resumed")
        }
        if (!current.hasWindowFocus()) {
            return FrogMediaSnapshot.unavailable("not_focused")
        }
        val audio = try {
            current.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        } catch (_: Exception) {
            null
        } ?: return FrogMediaSnapshot.unavailable("service_unavailable")

        val stream = try { audio.isMusicActive } catch (_: Exception) { null }
        val supportsMedia = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
        val media = if (supportsMedia) {
            try {
                // The public API returns active anonymized playback configurations.
                // Reduce to a single usage boolean immediately, never retain a
                // configuration or examine any player/device/session metadata.
                audio.activePlaybackConfigurations.any {
                    it.audioAttributes.usage == AudioAttributes.USAGE_MEDIA
                }
            } catch (_: Exception) {
                null
            }
        } else null
        return FrogMediaSnapshot.combine(stream, media, supportsMedia)
    }

    fun register(activity: MainActivity, engine: FlutterEngine) {
        val host = WeakReference(activity)
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "readActive" && call.method != "readDiagnostic") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val sample = try { snapshot(host.get()) } catch (_: Exception) {
                FrogMediaSnapshot.unavailable("unavailable")
            }
            if (call.method == "readActive") result.success(sample.active)
            else result.success(sample.diagnostic())
        }
    }

    fun unregister(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler(null)
    }
}
