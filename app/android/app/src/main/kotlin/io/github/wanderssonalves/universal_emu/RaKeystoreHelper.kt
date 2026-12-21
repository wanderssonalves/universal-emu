package io.github.wanderssonalves.universal_emu

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class RaKeystoreHelper(
    private val keystoreAlias: String = DEFAULT_KEYSTORE_ALIAS,
) {
    fun handleProtectSecret(arguments: Any?, result: MethodChannel.Result) {
        val plain = extractStringArg(arguments, "plain", "value", "secret", "text", "data")
        if (plain == null) {
            result.error("INVALID_ARG", "Missing plaintext argument", null)
            return
        }
        try {
            result.success(protectSecret(plain))
        } catch (e: Exception) {
            result.error("KEYSTORE_ERROR", e.message ?: "Failed to encrypt secret", null)
        }
    }

    fun handleUnprotectSecret(arguments: Any?, result: MethodChannel.Result) {
        val cipherB64 = extractStringArg(
            arguments,
            "cipher",
            "cipherB64",
            "ciphertext",
            "value",
            "secret",
            "data",
        )
        if (cipherB64 == null) {
            result.error("INVALID_ARG", "Missing ciphertext argument", null)
            return
        }
        try {
            result.success(unprotectSecret(cipherB64))
        } catch (e: Exception) {
            result.error("KEYSTORE_ERROR", e.message ?: "Failed to decrypt secret", null)
        }
    }

    fun protectSecret(plain: String): String {
        val secretKey = getOrCreateSecretKey()
        val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, secretKey)
        val iv = cipher.iv
        if (iv == null || iv.size != GCM_IV_LENGTH_BYTES) {
            throw IllegalStateException("Unexpected GCM IV length: ${iv?.size ?: 0}")
        }
        val encrypted = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        val combined = ByteArray(iv.size + encrypted.size)
        System.arraycopy(iv, 0, combined, 0, iv.size)
        System.arraycopy(encrypted, 0, combined, iv.size, encrypted.size)
        return Base64.encodeToString(combined, Base64.NO_WRAP)
    }

    fun unprotectSecret(cipherB64: String): String {
        val combined = Base64.decode(cipherB64, Base64.DEFAULT)
        if (combined.size <= GCM_IV_LENGTH_BYTES) {
            throw IllegalArgumentException("Ciphertext payload is too short")
        }
        val iv = combined.copyOfRange(0, GCM_IV_LENGTH_BYTES)
        val encrypted = combined.copyOfRange(GCM_IV_LENGTH_BYTES, combined.size)
        val secretKey = getOrCreateSecretKey()
        val cipher = Cipher.getInstance(AES_GCM_TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, secretKey, GCMParameterSpec(GCM_TAG_LENGTH_BITS, iv))
        val plainBytes = cipher.doFinal(encrypted)
        return String(plainBytes, Charsets.UTF_8)
    }

    private fun getOrCreateSecretKey(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE_PROVIDER).apply { load(null) }
        if (keyStore.containsAlias(keystoreAlias)) {
            val existing = (keyStore.getEntry(keystoreAlias, null) as? KeyStore.SecretKeyEntry)?.secretKey
            if (existing != null) return existing
        }
        val keyGenerator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE_PROVIDER)
        val spec = KeyGenParameterSpec.Builder(
            keystoreAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()
        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }

    private fun extractStringArg(arguments: Any?, vararg keys: String): String? {
        if (arguments is String) return arguments
        if (arguments is Map<*, *>) {
            for (key in keys) {
                val value = arguments[key]
                if (value is String) return value
            }
        }
        return null
    }

    companion object {
        const val DEFAULT_KEYSTORE_ALIAS = "universal_emu_ra_key"
        private const val ANDROID_KEYSTORE_PROVIDER = "AndroidKeyStore"
        private const val AES_GCM_TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_IV_LENGTH_BYTES = 12
        private const val GCM_TAG_LENGTH_BITS = 128
    }
}
