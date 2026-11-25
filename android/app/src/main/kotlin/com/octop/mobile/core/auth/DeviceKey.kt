package com.octop.mobile.core.auth

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.Signature
import java.security.spec.ECGenParameterSpec

/**
 * 设备长期密钥（AndroidKeyStore 内的 EC P-256 密钥对）。
 * 私钥不可导出；Dart 只通过通道请求签名。
 */
object DeviceKey {

    private const val TAG = "DeviceKey"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val ALIAS = "octop_device_key"
    private const val CURVE = "secp256r1"

    class UnavailableException(message: String, cause: Throwable? = null) :
        Exception(message, cause)

    fun publicKeyDerBase64(): String {
        val entry = entryOrCreate()
        val encoded = entry.certificate.publicKey.encoded
            ?: throw UnavailableException("设备公钥为空")
        return Base64.encodeToString(encoded, Base64.NO_WRAP)
    }

    fun signRequest(
        method: String,
        pathWithQuery: String,
        timestampSeconds: Long,
        nonce: String
    ): String = signBase64(
        PopAuth.canonical(method, pathWithQuery, timestampSeconds, nonce)
    )

    fun signBase64(code: String): String {
        val entry = entryOrCreate()
        return try {
            val signer = Signature.getInstance("SHA256withECDSA")
            signer.initSign(entry.privateKey)
            signer.update(code.toByteArray(Charsets.UTF_8))
            Base64.encodeToString(signer.sign(), Base64.NO_WRAP)
        } catch (e: Throwable) {
            Log.w(TAG, "设备签名失败: ${e.message}")
            throw UnavailableException("设备签名失败：${e.message ?: "Keystore 异常"}", e)
        }
    }

    private fun keyStore(): KeyStore =
        KeyStore.getInstance(KEYSTORE).apply { load(null) }

    private fun entryOrCreate(): KeyStore.PrivateKeyEntry {
        val ks = try {
            keyStore()
        } catch (e: Throwable) {
            throw UnavailableException("AndroidKeyStore 不可用：${e.message ?: "未知错误"}", e)
        }

        readEntry(ks)?.let { return it }

        runCatching { if (ks.containsAlias(ALIAS)) ks.deleteEntry(ALIAS) }
            .onFailure { Log.w(TAG, "清理失效密钥失败: ${it.message}") }

        try {
            generate(ks)
        } catch (e: Throwable) {
            Log.w(TAG, "生成设备密钥失败: ${e.message}")
            throw UnavailableException("生成设备密钥失败：${e.message ?: "系统不支持 EC P-256"}", e)
        }

        return readEntry(ks)
            ?: throw UnavailableException("生成设备密钥后仍读不到密钥")
    }

    private fun readEntry(ks: KeyStore): KeyStore.PrivateKeyEntry? = try {
        ks.getEntry(ALIAS, null) as? KeyStore.PrivateKeyEntry
    } catch (e: Throwable) {
        Log.w(TAG, "读取设备密钥失败: ${e.message}")
        null
    }

    private fun generate(ks: KeyStore) {
        val generator = KeyPairGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_EC,
            KEYSTORE
        )
        val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_SIGN)
            .setAlgorithmParameterSpec(ECGenParameterSpec(CURVE))
            .setDigests(KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(false)
            .build()
        generator.initialize(spec)
        generator.generateKeyPair()
    }
}
