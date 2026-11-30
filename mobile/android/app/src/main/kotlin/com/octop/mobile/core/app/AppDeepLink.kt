package com.octop.mobile.core.app

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * One-shot deep link into a ticket. The notification intent or a push sets the
 * id; the Compose shell consumes it once and navigates to `ticket/<id>`.
 */
object AppDeepLink {
    private val _ticketId = MutableStateFlow<String?>(null)
    val ticketId = _ticketId.asStateFlow()

    fun openTicket(id: String) {
        val clean = id.trim()
        if (clean.isNotEmpty()) _ticketId.value = clean
    }

    fun consume(): String? {
        val id = _ticketId.value
        _ticketId.value = null
        return id
    }
}
