package com.wangzan101.mika.ui

/** 复制自 Mika `ui/ChatViewModel.kt`：小窗只放画面，状态靠边框光。 */
enum class PipMode { Running, NeedsYou, Done }

data class PipUi(
    val visible: Boolean = false,
    val mode: PipMode = PipMode.Running,
    val expanded: Boolean = false,
    val closed: Boolean = false,
)
