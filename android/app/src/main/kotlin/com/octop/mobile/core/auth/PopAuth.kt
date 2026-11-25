package com.octop.mobile.core.auth

import java.net.URI
import java.security.SecureRandom
import java.util.Base64

/**
 * 逐请求 PoP（proof of possession）签名规范。
 *
 * 规范化字符串（UTF-8）四行，`\n` 分隔：
 *
 *     METHOD
 *     PATH_WITH_QUERY
 *     TIMESTAMP
 *     NONCE
 *
 * - METHOD 大写；
 * - PATH_WITH_QUERY 是请求路径 + `?` + 原始 query（无 query 则不含 `?`）；
 * - TIMESTAMP 是 Unix 秒；
 * - NONCE 是 base64url 随机串（8-64 字符）；
 * - 不签 body。
 *
 * 这里只放纯逻辑，方便 JVM 单测；真正的 Keystore 签名在 [DeviceKey]。
 */
object PopAuth {

    const val HEADER_TIMESTAMP = "X-Octop-Timestamp"
    const val HEADER_NONCE = "X-Octop-Nonce"
    const val HEADER_SIGNATURE = "X-Octop-Signature"

    /** 只有长期 app_key 需要 PoP；旧 JWT 不参与。 */
    const val APP_KEY_PREFIX = "octop_ak_"

    private const val NONCE_BYTES = 18 // base64url 无填充后 24 字符，落在 8-64 之间
    private val random = SecureRandom()

    fun isAppKey(token: String): Boolean = token.startsWith(APP_KEY_PREFIX)

    fun canonical(
        method: String,
        pathWithQuery: String,
        timestampSeconds: Long,
        nonce: String
    ): String = buildString {
        append(method.uppercase())
        append('\n')
        append(pathWithQuery)
        append('\n')
        append(timestampSeconds)
        append('\n')
        append(nonce)
    }

    /** 生成 base64url（无填充）随机串；长度 24，满足 8-64 字符约束。 */
    fun newNonce(): String {
        val bytes = ByteArray(NONCE_BYTES)
        random.nextBytes(bytes)
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)
    }

    fun headerValues(
        timestampSeconds: Long,
        nonce: String,
        signatureBase64: String
    ): Map<String, String> = linkedMapOf(
        HEADER_TIMESTAMP to timestampSeconds.toString(),
        HEADER_NONCE to nonce,
        HEADER_SIGNATURE to signatureBase64
    )

    /**
     * 生成一次请求的鉴权头。
     *
     * 空 token 不产生任何头；JWT 只带 Authorization；`octop_ak_` 开头的 app_key
     * 额外带三个 PoP 头。`sign` 接收（大写方法、路径+query、秒级时间戳、nonce），
     * 返回 base64 DER ECDSA-P256-SHA256 签名。
     */
    fun authHeaders(
        token: String,
        method: String,
        urlOrPath: String,
        timestampSeconds: Long,
        nonce: String,
        sign: (method: String, pathWithQuery: String, timestampSeconds: Long, nonce: String) -> String
    ): Map<String, String> {
        if (token.isBlank()) return emptyMap()
        val headers = linkedMapOf("Authorization" to "Bearer $token")
        if (!isAppKey(token)) return headers

        val normalizedMethod = method.uppercase()
        val pathWithQuery = pathWithQuery(urlOrPath)
        val signature = sign(normalizedMethod, pathWithQuery, timestampSeconds, nonce)
        headers.putAll(headerValues(timestampSeconds, nonce, signature))
        return headers
    }

    /**
     * 从绝对 URL（http/https/ws/wss）或相对路径里取出 PATH_WITH_QUERY。
     *
     * 必须保留原始 query（不重排、不重新编码），服务端按收到的请求行验签。
     */
    fun pathWithQuery(urlOrPath: String): String {
        val raw = urlOrPath.trim()
        if (raw.isEmpty()) return "/"
        val withoutFragment = raw.substringBefore('#')
        if (withoutFragment.contains("://")) {
            runCatching {
                val uri = URI(withoutFragment)
                val path = uri.rawPath?.takeIf { it.isNotEmpty() } ?: "/"
                val query = uri.rawQuery
                return if (query.isNullOrEmpty()) path else "$path?$query"
            }
        }
        return if (withoutFragment.startsWith("/")) withoutFragment else "/$withoutFragment"
    }
}
