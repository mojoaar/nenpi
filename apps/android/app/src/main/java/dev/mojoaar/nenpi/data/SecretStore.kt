package dev.mojoaar.nenpi.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import java.security.GeneralSecurityException
import java.security.KeyStore
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

object SecretAccounts {
    const val COMMAND_CODE = "commandCode"
    const val OPEN_CODE_GO = "openCodeGo"
    const val OPEN_CODE_ORG_ID = "openCodeGo.orgID"
    const val DEEP_SEEK = "deepSeek"

    fun forProvider(provider: dev.mojoaar.nenpi.domain.ProviderId): String = when (provider) {
        dev.mojoaar.nenpi.domain.ProviderId.COMMAND_CODE -> COMMAND_CODE
        dev.mojoaar.nenpi.domain.ProviderId.OPEN_CODE_GO -> OPEN_CODE_GO
        dev.mojoaar.nenpi.domain.ProviderId.DEEP_SEEK -> DEEP_SEEK
    }
}

interface SecretStore {
    fun get(account: String): String?
    fun save(account: String, value: String)
    fun delete(account: String)
    fun hadReadError(account: String): Boolean = false
}

class AndroidSecretStore(context: Context) : SecretStore {
    private val prefs = context.getSharedPreferences("nenpi_secrets", Context.MODE_PRIVATE)
    private val alias = "nenpi.secrets.v1"
    @Volatile
    private var cachedKey: SecretKey? = null
    private val unreadableAccounts = mutableSetOf<String>()

    @Synchronized
    override fun get(account: String): String? {
        val raw = prefs.getString(account, null) ?: return null
        return try {
            val decrypted = decrypt(raw)
            unreadableAccounts.remove(account)
            decrypted
        } catch (error: KeyPermanentlyInvalidatedException) {
            Log.w("NenpiSecretStore", "Keystore key invalidated for $account", error)
            unreadableAccounts.add(account)
            prefs.edit().remove(account).apply()
            null
        } catch (error: AEADBadTagException) {
            Log.w("NenpiSecretStore", "Corrupt ciphertext for $account", error)
            unreadableAccounts.add(account)
            prefs.edit().remove(account).apply()
            null
        } catch (error: GeneralSecurityException) {
            Log.w("NenpiSecretStore", "Keystore read failed for $account", error)
            unreadableAccounts.add(account)
            null
        } catch (error: IllegalArgumentException) {
            Log.w("NenpiSecretStore", "Malformed secret entry for $account", error)
            unreadableAccounts.add(account)
            null
        }
    }

    @Synchronized
    override fun hadReadError(account: String): Boolean = account in unreadableAccounts

    @Synchronized
    override fun save(account: String, value: String) {
        prefs.edit().putString(account, encrypt(value)).apply()
        unreadableAccounts.remove(account)
    }

    @Synchronized
    override fun delete(account: String) {
        prefs.edit().remove(account).apply()
        unreadableAccounts.remove(account)
    }

    @Synchronized
    private fun secretKey(): SecretKey {
        cachedKey?.let { return it }
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getKey(alias, null) as? SecretKey)?.let {
            cachedKey = it
            return it
        }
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
        return generator.generateKey().also { cachedKey = it }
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
