package com.octop.mobile

import android.app.Application
import com.octop.mobile.core.auth.TokenStore
import com.octop.mobile.core.system.PhoneLink
import com.octop.mobile.core.tools.ToolRegistry
import com.wangzan101.mika.cap.phone.PhoneServices

class OctopApplication : Application(), PhoneServices.Owner {
    override val phone: PhoneServices by lazy { PhoneServices(this) }

    override fun onCreate() {
        super.onCreate()
        TokenStore.init(this)
        ToolRegistry.init(this)
        // 手机操控（Mika 同款无线调试 + 虚拟屏）：看门狗随进程启动
        phone.start()
        // 反向通道：手机主动连 NAS，等它下发工具调用
        PhoneLink.start(this)
    }
}
