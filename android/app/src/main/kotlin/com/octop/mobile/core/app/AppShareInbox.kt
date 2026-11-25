package com.octop.mobile.core.app

import android.net.Uri
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

/** 别的 App（微信等）分享进来的内容，等对话页取走。 */
data class SharedContent(val text: String, val uris: List<Uri>)

object AppShareInbox {
    private val _pending = MutableStateFlow<SharedContent?>(null)
    val pending = _pending.asStateFlow()

    fun offer(text: String?, uris: List<Uri>) {
        val clean = text?.trim().orEmpty()
        if (clean.isEmpty() && uris.isEmpty()) return
        // 连续分享两次时合并，别把前一次冲掉
        val old = _pending.value
        val mergedText = listOfNotNull(
            old?.text?.takeIf { it.isNotBlank() },
            clean.takeIf { it.isNotBlank() }
        ).joinToString("\n\n")
        _pending.value = SharedContent(
            text = mergedText,
            uris = old?.uris.orEmpty() + uris
        )
    }

    fun consume(): SharedContent? {
        val value = _pending.value
        _pending.value = null
        return value
    }
}
