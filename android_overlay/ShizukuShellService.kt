package ru.meshup.meshup_app

import java.io.File

/**
 * Shizuku user service: runs as shell (ADB) and can read the Mi Fitness folder
 * under /sdcard/Android/data, which a normal app cannot. Only a small text window
 * around the auth key leaves this process.
 */
class ShizukuShellService : IMeshupShell.Stub() {
    private val markers = listOf("encryptKey", "encrypt_key", "authKey", "auth_key")

    override fun authKeyContext(path: String, radius: Int): String {
        val limit = radius.coerceIn(512, 32 * 1024)
        return try {
            val text = File(path).readText(Charsets.ISO_8859_1)
            val index = markers.map { text.indexOf(it) }.filter { it >= 0 }.minOrNull()
                ?: return ""
            text.substring(maxOf(0, index - limit), minOf(text.length, index + limit))
        } catch (_: Throwable) {
            ""
        }
    }
}