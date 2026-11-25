package com.octop.mobile.core.auth

/**
 * 把长期 app_key 变成一次请求的 Header 集合：Bearer + 可选 PoP。
 *
 * 设备密钥不可用时 [DeviceKey] 会抛 [DeviceKey.UnavailableException]，
 * 这里让它继续向上抛——调用方必须明确失败，绝不回退成不带签名的明文请求。
 */
object AppKeyAuth {

    fun requestHeaders(token: String, method: String, urlOrPath: String): Map<String, String> {
        if (token.isBlank()) return emptyMap()
        if (!PopAuth.isAppKey(token)) {
            return linkedMapOf("Authorization" to "Bearer $token")
        }
        val timestamp = System.currentTimeMillis() / 1000
        val nonce = PopAuth.newNonce()
        return PopAuth.authHeaders(
            token = token,
            method = method,
            urlOrPath = urlOrPath,
            timestampSeconds = timestamp,
            nonce = nonce,
            sign = DeviceKey::signRequest
        )
    }
}
