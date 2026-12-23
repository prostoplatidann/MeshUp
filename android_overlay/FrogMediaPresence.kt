package ru.meshup.meshup_app

import android.content.Context
import android.media.AudioManager
import androidx.lifecycle.Lifecycle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/** Foreground snapshot only. Never identifies the media app, track or player. */
internal object FrogMediaPresence {
    private const val CHANNEL = "ru.meshup/frog_media_presence"

    fun register(activity: MainActivity, engine: FlutterEngine) {
        val host = WeakReference(activity)
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method != "readActive") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            // A resumed activity alone may be visible alongside another window. Require
            // window focus too; a dialog, background or unavailable service is unknown.
            val current = host.get()
            val active = try {
                if (current == null || current.isFinishing || current.isDestroyed ||
                    current.lifecycle.currentState != Lifecycle.State.RESUMED ||
                    !current.hasWindowFocus()) null
                else (current.getSystemService(Context.AUDIO_SERVICE) as? AudioManager)?.isMusicActive
            } catch (_: Exception) {
                null
            }
            result.success(active)
        }
    }

    fun unregister(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler(null)
    }
}
