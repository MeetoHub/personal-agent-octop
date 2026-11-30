package com.octop.mobile

import android.app.Activity
import android.os.Bundle
import android.view.Gravity
import android.widget.TextView

/**
 * Health Connect 的权限说明页。
 *
 * Android 14 起，targetSdk 34+ 的应用请求健康权限时，系统会查找
 * `androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE` 和
 * `VIEW_PERMISSION_USAGE`（category HEALTH_PERMISSIONS）对应的 Activity。
 * 没有声明时授权页不会正常弹出，表现就是「点授权没反应」。
 */
class HealthPermissionsRationaleActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val text = TextView(this).apply {
            this.text = "Octop 读取 Health Connect 中的步数、睡眠、心率、运动记录和体重，" +
                "用于健康页展示，并按你的设置同步到你的云端账号。\n\n" +
                "只有你在这里授权后才会读取；你可以随时在系统的 Health Connect 设置里关闭授权，关闭后立即停止读取。"
            textSize = 16f
            setPadding(56, 120, 56, 56)
            gravity = Gravity.START
        }
        setContentView(text)
    }
}
