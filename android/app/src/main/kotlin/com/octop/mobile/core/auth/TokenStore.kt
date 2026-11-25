package com.octop.mobile.core.auth

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * 本地凭据落盘：只保存长期 app_key 及元数据，不保存账号密码。
 * 沿用旧版文件名与键名，Flutter 覆盖安装后仍保持登录。
 */
object TokenStore {

    private const val TAG = "TokenStore"
    private const val FILE_SECURE = "octop_secure"
    private const val FILE_FALLBACK = "octop_plain"
    private const val DEFAULT_BASE_URL = "http://192.168.1.100:8089"

    private const val K_LEGACY_TOKEN = "access_token"
    private const val K_APP_KEY = "app_key"
    private const val K_KEY_ID = "key_id"
    private const val K_ENDPOINT = "base_url"
    private const val K_DEVICE_INFO = "device_info"
    private const val K_BRIDGE_TOKEN = "bridge_token"
    private const val K_BRIDGE_ON = "bridge_enabled"

    private var prefs: SharedPreferences? = null
    private var encrypted: Boolean = false

    fun init(context: Context) {
        if (prefs != null) return
        val app = context.applicationContext
        prefs = runCatching {
            val masterKey = MasterKey.Builder(app)
                .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                .build()
            encrypted = true
            EncryptedSharedPreferences.create(
                app,
                FILE_SECURE,
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
            ) as SharedPreferences
        }.getOrElse { e ->
            Log.w(TAG, "Keystore 不可用，降级为普通存储: ${e.message}")
            encrypted = false
            app.getSharedPreferences(FILE_FALLBACK, Context.MODE_PRIVATE)
        }
    }

    val isEncrypted: Boolean get() = encrypted

    fun saveAppKey(appKey: String, keyId: String, baseUrl: String, deviceInfo: String) {
        prefs?.edit()
            ?.putString(K_APP_KEY, appKey)
            ?.putString(K_KEY_ID, keyId)
            ?.putString(K_ENDPOINT, normalize(baseUrl))
            ?.putString(K_DEVICE_INFO, deviceInfo)
            ?.remove(K_LEGACY_TOKEN)
            ?.apply()
    }

    fun setEndpoint(endpoint: String) {
        prefs?.edit()?.putString(K_ENDPOINT, endpoint)?.apply()
    }

    fun appKey(): String? = prefs?.getString(K_APP_KEY, null)?.takeIf { it.isNotBlank() }

    fun keyId(): String = prefs?.getString(K_KEY_ID, "").orEmpty()

    fun deviceInfo(): String = prefs?.getString(K_DEVICE_INFO, "").orEmpty()

    fun endpoint(): String = prefs?.getString(K_ENDPOINT, null)?.takeIf { it.isNotBlank() }
        ?: prefs?.getString("endpoint", null)?.takeIf { it.isNotBlank() }
        ?: DEFAULT_BASE_URL

    fun bridgeToken(): String {
        prefs?.getString(K_BRIDGE_TOKEN, null)?.takeIf { it.isNotBlank() }?.let { return it }
        val fresh = java.util.UUID.randomUUID().toString().replace("-", "").take(24)
        prefs?.edit()?.putString(K_BRIDGE_TOKEN, fresh)?.apply()
        return fresh
    }

    fun bridgeEnabled(): Boolean = prefs?.getBoolean(K_BRIDGE_ON, true) ?: true

    fun setBridgeEnabled(on: Boolean) {
        prefs?.edit()?.putBoolean(K_BRIDGE_ON, on)?.apply()
    }

    fun clearAppKey() {
        prefs?.edit()
            ?.remove(K_APP_KEY)
            ?.remove(K_KEY_ID)
            ?.remove(K_LEGACY_TOKEN)
            ?.apply()
    }

    fun clearAll() {
        prefs?.edit()?.clear()?.apply()
    }

    private fun normalize(raw: String): String {
        var value = raw.trim().trimEnd('/')
        if (value.isEmpty()) return value
        if (!value.startsWith("http://") && !value.startsWith("https://")) {
            value = "http://$value"
        }
        val rest = value.substringAfter("://")
        if (!rest.contains(':')) value = "$value:8089"
        return value
    }
}
