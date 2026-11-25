package com.octop.mobile.core.app

/**
 * 进程级前台标记，由 MainActivity 的 onStart/onStop 维护。
 *
 * 用它来避免「用户正在看聊天页，还被弹一条完成通知」。
 */
object AppForeground {
    @Volatile
    var visible: Boolean = false
}
