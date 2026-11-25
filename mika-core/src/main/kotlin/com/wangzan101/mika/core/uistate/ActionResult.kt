package com.wangzan101.mika.core.uistate

/** Copied/simplified from Mika core/uistate/ScreenPort.kt (fields beyond reason are not needed by the helper). */
sealed interface ActionResult {
    data class Ok(val changed: Boolean? = null, val appSwitched: String? = null) : ActionResult
    data class Failed(val reason: String, val hint: String? = null) : ActionResult
}
