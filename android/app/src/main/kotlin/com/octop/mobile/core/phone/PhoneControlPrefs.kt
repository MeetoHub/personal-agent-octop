package com.octop.mobile.core.phone

import android.content.Context

/** 手机操控的本地开关。默认关闭：配对只代表通道就绪，不代表允许 router 动手机。 */
object PhoneControlPrefs {
    private const val PREFS = "phone_control"
    private const val KEY_ALLOW_ROUTER = "allow_router"
    private const val KEY_ALLOW_FOREGROUND = "allow_foreground"

    fun allowRouter(context: Context): Boolean =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_ALLOW_ROUTER, false)

    fun setAllowRouter(context: Context, allowed: Boolean) {
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_ALLOW_ROUTER, allowed).apply()
    }

    /** 第二层（无障碍前台操作）：默认关闭，开启后 router 才能在用户主屏上点/滑/输入。 */
    fun allowForeground(context: Context): Boolean =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_ALLOW_FOREGROUND, false)

    fun setAllowForeground(context: Context, allowed: Boolean) {
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_ALLOW_FOREGROUND, allowed).apply()
    }
}
