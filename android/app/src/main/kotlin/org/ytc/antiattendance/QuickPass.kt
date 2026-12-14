package org.ytc.antiattendance

import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.nfc.NfcAdapter
import android.nfc.cardemulation.CardEmulation
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal object QuickPass {
    private const val alias = "aaQuickPass"
    private fun prefs(context: Context) = context.getSharedPreferences(alias, Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .build()
        return KeyGenerator.getInstance("AES", "AndroidKeyStore").apply { init(spec) }.generateKey()
    }

    fun clear(context: Context) {
        check(prefs(context).edit().clear().commit())
        restoreRoute(context)
    }

    fun save(context: Context, number: Long, until: Long) {
        require(number > 0 && until > System.currentTimeMillis())
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val encrypted = cipher.iv + cipher.doFinal("$number:$until".toByteArray())
        check(prefs(context).edit().putString("value", Base64.encodeToString(encrypted, Base64.NO_WRAP)).commit())
        restoreRoute(context)
    }

    fun read(context: Context): Long? {
        if (context.getSystemService(KeyguardManager::class.java)?.isDeviceLocked != false) return null
        val value = prefs(context).getString("value", null) ?: return null
        return runCatching {
            val bytes = Base64.decode(value, Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, 12))
            val (number, expiry) = String(cipher.doFinal(bytes, 12, bytes.size - 12)).split(':')
            number.toLong().takeIf { it > 0 && expiry.toLong() > System.currentTimeMillis() }
        }.getOrNull()
    }

    fun restoreRoute(context: Context) {
        if (PassQueue.armed) return
        val adapter = NfcAdapter.getDefaultAdapter(context) ?: return
        val emulation = CardEmulation.getInstance(adapter)
        val component = ComponentName(context, DigitalPassService::class.java)
        if (prefs(context).contains("value") && (context.getSystemService(KeyguardManager::class.java)?.isDeviceLocked == true || read(context) != null)) {
            check(emulation.registerAidsForService(component, CardEmulation.CATEGORY_OTHER, listOf("F222222222")))
        } else {
            emulation.removeAidsForService(component, CardEmulation.CATEGORY_OTHER)
        }
    }
}
