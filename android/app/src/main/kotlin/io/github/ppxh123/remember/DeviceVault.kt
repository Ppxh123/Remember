package io.github.ppxh123.remember

import android.app.Activity
import android.app.KeyguardManager
import android.content.ClipData
import android.content.ClipboardManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.os.PersistableBundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.graphics.Color
import android.view.View
import android.view.ViewGroup
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

internal class DeviceVault(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "io.github.ppxh123.remember/vault")
    private val prefs = activity.getSharedPreferences("remember_device_vault", Activity.MODE_PRIVATE)
    private val keyguard = activity.getSystemService(KeyguardManager::class.java)
    private var pending: MethodChannel.Result? = null
    private var pendingReason: String? = null
    private var legacyApproved = false
    private var migratingKey: ByteArray? = null
    private var cancellation: CancellationSignal? = null
    private var activeKey: ByteArray? = null
    private var redacted = true
    private var backgroundCover: View? = null
    private var session = 0

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "unlock" -> unlock(call.arguments as String, result)
                    "usesLegacyCredentialActivity" -> result.success(usesLegacyCredentialActivity())
                    "lock" -> {
                        if (call.arguments == session) lock()
                        result.success(null)
                    }
                    "redacted" -> {
                        if (call.arguments == session && activeKey == null) {
                            redacted = true
                            releaseScreenProtection()
                        }
                        result.success(null)
                    }
                    "copySensitive" -> {
                        if (activeKey == null || call.argument<Int>("session") != session ||
                            !activity.hasWindowFocus()) {
                            result.error("locked", null, null)
                        } else {
                            val value = requireNotNull(call.argument<String>("value"))
                            val clip = ClipData.newPlainText("莫忘", value)
                            clip.description.extras = PersistableBundle().apply {
                                putBoolean("android.content.extra.IS_SENSITIVE", true)
                            }
                            activity.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
                            result.success(null)
                        }
                    }
                    "encrypt", "decrypt" -> {
                        val key = activeKey
                        if (key == null || call.argument<Int>("session") != session) {
                            result.error("locked", null, null)
                        } else {
                            val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
                            val encrypt = call.method == "encrypt"
                            try {
                                val cipher = cipher(SecretKeySpec(key, "AES"), if (encrypt) null else bytes)
                                result.success(if (encrypt) seal(cipher, bytes) else unseal(cipher, bytes))
                            } finally {
                                if (encrypt) bytes.fill(0)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                if (pending === result) finish("unavailable")
                else result.error("unavailable", null, null)
            }
        }
    }

    private fun unlock(reason: String, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("unavailable", null, null)
            return
        }
        lock()
        if (!keyguard.isDeviceSecure) {
            result.error("no_device_lock", null, null)
            return
        }
        pending = result
        pendingReason = reason
        if (!usesLegacyCredentialActivity()) {
            val wrapped = wrappedKey()
            val key = wrappingKey(existing = wrapped != null, legacy = false)
            authenticateCipher(reason, cipher(key, wrapped)) { authorized ->
                complete(authorized, wrapped, legacy = false)
            }
        } else {
            launchLegacyAuthentication(reason)
        }
    }

    private fun usesLegacyCredentialActivity(): Boolean =
        Build.VERSION.SDK_INT < 30 || prefs.getBoolean(legacyKeyName, false)

    @android.annotation.TargetApi(30)
    private fun authenticateCipher(reason: String, cipher: Cipher, use: (Cipher) -> Unit) {
        val request = pending
        val signal = CancellationSignal()
        cancellation = signal
        BiometricPrompt.Builder(activity)
            .setTitle(reason)
            .setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL
            )
            .build()
            .authenticate(BiometricPrompt.CryptoObject(cipher), signal, activity.mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) {
                        if (pending !== request) return
                        val authorized = auth.cryptoObject?.cipher
                        if (authorized == null) finish("unavailable")
                        else use(authorized)
                    }

                    override fun onAuthenticationError(code: Int, message: CharSequence) {
                        if (pending !== request) return
                        finish(when (code) {
                            BiometricPrompt.BIOMETRIC_ERROR_CANCELED,
                            BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED -> "cancelled"
                            else -> "unavailable"
                        })
                    }
                })
    }

    @Suppress("DEPRECATION")
    private fun launchLegacyAuthentication(reason: String) {
        val intent = keyguard.createConfirmDeviceCredentialIntent(reason, null)
        if (intent == null) finish("no_device_lock")
        else activity.startActivityForResult(intent, legacyRequest)
    }

    fun onActivityResult(request: Int, result: Int) {
        if (request != legacyRequest || pending == null) return
        if (result != Activity.RESULT_OK) {
            finish("cancelled")
            return
        }
        // The result is delivered before onResume when the system UI covered the activity.
        legacyApproved = true
    }

    fun onPostResume() {
        if (!legacyApproved) return
        legacyApproved = false
        try {
            val wrapped = wrappedKey()
            val legacy = wrappingKey(existing = wrapped != null, legacy = true)
            val authorized = cipher(legacy, wrapped)
            if (Build.VERSION.SDK_INT >= 30 && wrapped != null) {
                // Upgrade the existing data key only after both operations are authorized.
                val key = unseal(authorized, wrapped)
                migratingKey = key
                val replacement = cipher(wrappingKey(existing = false, legacy = false), null)
                authenticateCipher(requireNotNull(pendingReason), replacement) { migration ->
                    try {
                        storeWrapped(seal(migration, key), legacy = false)
                        migratingKey = null
                        activate(key)
                    } catch (_: Exception) {
                        lock()
                        finish("unavailable")
                    }
                }
            } else {
                complete(authorized, wrapped, legacy = true)
            }
        } catch (_: Exception) {
            finish("unavailable")
        }
    }

    private fun complete(cipher: Cipher, wrapped: ByteArray?, legacy: Boolean) {
        try {
            val unlocked = if (wrapped == null) {
                val key = ByteArray(32).also(random::nextBytes)
                try {
                    storeWrapped(seal(cipher, key), legacy)
                    key
                } catch (error: Exception) {
                    key.fill(0)
                    throw error
                }
            } else {
                unseal(cipher, wrapped)
            }
            activate(unlocked)
        } catch (_: Exception) {
            lock()
            finish("unavailable")
        }
    }

    private fun activate(key: ByteArray) {
        activeKey = key
        session++
        redacted = false
        if (Build.VERSION.SDK_INT >= 33) {
            activity.setRecentsScreenshotEnabled(false)
        }
        finish()
    }

    private fun storeWrapped(wrapped: ByteArray, legacy: Boolean) {
        val encoded = Base64.encodeToString(wrapped, Base64.NO_WRAP)
        check(prefs.edit().putString(wrappedKeyName, encoded).putBoolean(legacyKeyName, legacy).commit())
    }

    private fun wrappedKey() = prefs.getString(wrappedKeyName, null)
        ?.let { Base64.decode(it, Base64.NO_WRAP) }

    private fun wrappingKey(existing: Boolean, legacy: Boolean): SecretKey {
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val alias = if (legacy) legacyAlias else operationAlias
        if (existing) return checkNotNull(keys.getKey(alias, null) as? SecretKey)
        keys.deleteEntry(alias)
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").let {
            val spec = KeyGenParameterSpec.Builder(
                alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            ).setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setUserAuthenticationRequired(true)
            if (!legacy && Build.VERSION.SDK_INT >= 30) {
                spec.setUserAuthenticationParameters(
                    0, KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL
                )
            } else {
                @Suppress("DEPRECATION")
                spec.setUserAuthenticationValidityDurationSeconds(10)
            }
            it.init(spec.build())
            it.generateKey()
        }
    }

    private fun cipher(key: SecretKey, combined: ByteArray?): Cipher =
        Cipher.getInstance("AES/GCM/NoPadding").apply {
            if (combined == null) {
                init(Cipher.ENCRYPT_MODE, key)
            } else {
                require(combined.size >= nonceSize + 16)
                init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, combined, 0, nonceSize))
            }
        }

    private fun seal(cipher: Cipher, bytes: ByteArray): ByteArray =
        cipher.iv + cipher.doFinal(bytes)

    private fun unseal(cipher: Cipher, bytes: ByteArray): ByteArray =
        cipher.doFinal(bytes, nonceSize, bytes.size - nonceSize)

    private fun finish(error: String? = null) {
        val result = pending
        pending = null
        pendingReason = null
        legacyApproved = false
        migratingKey?.fill(0)
        migratingKey = null
        cancellation = null
        if (error == null) result?.success(session)
        else result?.error(error, null, null)
    }

    fun lock() {
        activeKey?.fill(0)
        activeKey = null
        // Keep task snapshots protected while Flutter removes its last sensitive frame.
    }

    fun lockForBackground() {
        lock()
        if (redacted || Build.VERSION.SDK_INT >= 33 || backgroundCover != null) return
        val decor = activity.window.decorView as? ViewGroup ?: return
        View(activity).apply {
            setBackgroundColor(Color.BLACK)
            decor.addView(this, ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            backgroundCover = this
        }
    }

    fun releaseScreenProtection() {
        if (redacted && activity.hasWindowFocus()) {
            if (Build.VERSION.SDK_INT >= 33) activity.setRecentsScreenshotEnabled(true)
            backgroundCover?.let { (it.parent as? ViewGroup)?.removeView(it) }
            backgroundCover = null
        }
    }

    fun dispose() {
        lock()
        val signal = cancellation
        finish("cancelled")
        signal?.cancel()
        channel.setMethodCallHandler(null)
    }

    private companion object {
        val random = SecureRandom()
        const val legacyRequest = 20541
        const val operationAlias = "remember.vault.wrapping.operation.v1"
        const val legacyAlias = "remember.vault.wrapping.legacy.v1"
        const val wrappedKeyName = "wrapped_data_key_v1"
        const val legacyKeyName = "legacy_wrapping_key"
        const val nonceSize = 12
    }
}
