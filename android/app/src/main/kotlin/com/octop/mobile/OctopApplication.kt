package com.octop.mobile

import android.app.Application
import com.octop.mobile.core.auth.TokenStore

class OctopApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        TokenStore.init(this)
    }
}
