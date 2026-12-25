package dev.mojoaar.nenpi.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

object SecretAccounts {
    const val COMMAND_CODE = "commandCode"
    const val OPEN_CODE_GO = "openCodeGo"
    const val OPEN_CODE_ORG_ID = "openCodeGo.orgID"
    const val DEEP_SEEK = "deepSeek"
}

interface SecretStore {
    fun get(account: String): String?
    fun save(account: String, value: String)
    fun delete(account: String)
}

class AndroidSecretStore(context: Context) : SecretStore {
    private val prefs = context.getSharedPreferences("nenpi_secrets", Context.MODE_PRIVATE)
    private val alias = "nenpi.secrets.v1"

    override fun get(account: String): String? {
        val raw = prefs.getString(account, null) ?: return null
        return try {
            decrypt(raw)
        } catch (_: Exception) {
            null
        }
    }

    override fun save(account: String, value: String) {
        prefs.edit().putString(account, encrypt(value)).apply()
    }

    override fun delete(account: String) {
        prefs.edit().remove(account).apply()
    }

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build()
        )
        return generator.generateKey()
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val iv = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
        val body = Base64.encodeToString(cipher.doFinal(value.toByteArray(Charsets.UTF_8)), Base64.NO_WRAP)
        return "$iv:$body"
    }

    private fun decrypt(raw: String): String {
        val (ivText, bodyText) = raw.split(':', limit = 2)
        val iv = Base64.decode(ivText, Base64.NO_WRAP)
        val body = Base64.decode(bodyText, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(body), Charsets.UTF_8)
    }
}
