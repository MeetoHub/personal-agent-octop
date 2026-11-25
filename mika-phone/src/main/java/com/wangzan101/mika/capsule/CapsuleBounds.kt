package com.wangzan101.mika.capsule

// Copied from Mika capsule/CapsuleControls.kt (overlay layout helpers).
data class CapsuleAppBounds(val left: Int, val top: Int, val right: Int, val bottom: Int)

object CapsuleFullscreen {
    fun matches(width: Int, height: Int, statusBarVisible: Boolean?, app: CapsuleAppBounds?,
        navigationInset: Int = 0, leftInset: Int = 0, topInset: Int = 0, rightInset: Int = 0): Boolean =
        statusBarVisible == false && width > 0 && height > 0 && app != null &&
            app.left <= leftInset.coerceIn(0, width / 2) && app.top <= topInset.coerceIn(0, height / 2) &&
            app.right >= width - rightInset.coerceIn(0, width / 2) &&
            app.bottom >= height - navigationInset.coerceIn(0, height / 2)
}
