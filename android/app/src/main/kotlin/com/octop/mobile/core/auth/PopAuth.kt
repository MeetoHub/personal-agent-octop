package com.octop.mobile.core.auth

import java.net.URI
import java.security.SecureRandom
import java.util.Base64

/** 逐请求 PoP：METHOD\nPATH_WITH_QUERY\nTIMESTAMP\nNONCE（不签 body）。 */
object PopAuth {

    private val random = SecureRandom()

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
