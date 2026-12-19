package ru.meshup.meshup_app

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import java.security.MessageDigest
import java.util.Locale
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Stores credentials entered by the user for one selected Android device. */
internal class BandPairingVault(context: Context, address: String) {
    private val preferences = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val entry = MessageDigest.getInstance("SHA-256")
        .digest(address.uppercase(Locale.ROOT).toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it) }
    private val alias = "meshup_band_pairing_v1_$entry"

    fun hasSaved(): Boolean = synchronized(lock) {
        runCatching { preferences.contains(entry) && keyStore().containsAlias(alias) }
            .getOrDefault(false)
    }

    fun load(): String = synchronized(lock) {
        runCatching {
            val stored = preferences.getString(entry, null) ?: return@runCatching ""
            val (iv, ciphertext) = stored.split(":", limit = 2)
            val key = existingKey(keyStore()) ?: return@runCatching ""
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, decode(iv)))
            cipher.updateAAD(alias.toByteArray(Charsets.UTF_8))
            val plaintext = cipher.doFinal(decode(ciphertext))
            try {
                val value = JSONObject(String(plaintext, Charsets.UTF_8))
                val pair = value.getString("pair")
                val device = value.getString("device")
                if (valid(pair, device)) value.toString() else ""
            } finally {
                plaintext.fill(0)
            }
        }.getOrDefault("")
    }

    fun save(pair: String, device: String): Boolean = synchronized(lock) {
        if (!valid(pair, device)) return@synchronized false
        runCatching {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            val key = existingKey(keyStore()) ?: createKey()
            cipher.init(Cipher.ENCRYPT_MODE, key)
            cipher.updateAAD(alias.toByteArray(Charsets.UTF_8))
            val plaintext = JSONObject().put("pair", pair).put("device", device)
                .toString().toByteArray(Charsets.UTF_8)
            val ciphertext = try {
                cipher.doFinal(plaintext)
            } finally {
                plaintext.fill(0)
            }
            preferences.edit().putString(entry, "${encode(cipher.iv)}:${encode(ciphertext)}").commit()
        }.getOrDefault(false)
    }

    fun forget(): Boolean = synchronized(lock) {
        runCatching {
            // Erase the device's key before removing the encrypted record.
            keyStore().apply { if (containsAlias(alias)) deleteEntry(alias) }
            preferences.edit().remove(entry).commit()
        }.getOrDefault(false)
    }

    private fun existingKey(store: KeyStore): SecretKey? =
        (store.getEntry(alias, null) as? KeyStore.SecretKeyEntry)?.secretKey

    private fun createKey(): SecretKey {
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        val spec = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setRandomizedEncryptionRequired(true)
            .build()
        generator.init(spec)
        return generator.generateKey()
    }

    private companion object {
        const val PREFS = "meshup_band_pairing_vault"
        const val KEYSTORE = "AndroidKeyStore"
        val lock = Any()
        val hexadecimalKey = Regex("[a-fA-F0-9]{32}")

        fun valid(pair: String, device: String) =
            hexadecimalKey.matches(pair) && device.length <= 128 && device.none { it.isISOControl() }

        fun keyStore(): KeyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        fun encode(bytes: ByteArray): String = Base64.encodeToString(bytes, Base64.NO_WRAP)
        fun decode(encoded: String): ByteArray = Base64.decode(encoded, Base64.NO_WRAP)
    }
}
