package com.octop.mobile

import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.result.ActivityResultLauncher
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import androidx.health.connect.client.PermissionController
import com.octop.mobile.core.system.HealthConnectSource
import com.octop.mobile.core.app.AppDeepLink
import com.octop.mobile.core.app.AppShareInbox
import com.octop.mobile.core.service.OctopForegroundService
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    // Health Connect 的授权必须走 ActivityResultRegistry（ComponentActivity），
    // 直接 startActivityForResult 在 Android 14+ 上会被系统拒绝。
    private val healthPermissionLauncher: ActivityResultLauncher<Set<String>> =
        registerForActivityResult(
            PermissionController.createRequestPermissionResultContract()
        ) { /* 授权结果由 Dart 侧重新查询 grantedPermissions */ }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
        }
        // 虚拟屏 / 桌面胶囊的前提之一：进程常驻。Activity 在前台时启动不会被系统拦。
        runCatching { OctopForegroundService.start(this) }
        handleIntent(intent)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        ComposerMediaBridge.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        OctopNativeChannel.onPermissionResult(requestCode, grantResults)
        ComposerMediaBridge.onPermissionResult(requestCode, grantResults)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        OctopNativeChannel.register(this, flutterEngine, healthPermissionLauncher)
        PhoneControlExtChannel.register(this, flutterEngine)
        ComposerMediaBridge.register(this, flutterEngine)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        intent.getStringExtra("ticket_id")?.let(AppDeepLink::openTicket)
        val action = intent.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            ?: intent.getStringExtra(Intent.EXTRA_SUBJECT)
        val streamed = when (action) {
            Intent.ACTION_SEND -> listOfNotNull(
                IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
            )
            else -> IntentCompat.getParcelableArrayListExtra(
                intent, Intent.EXTRA_STREAM, Uri::class.java
            ).orEmpty()
        }
        val clipped = intent.clipData?.let { clip ->
            (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
        }.orEmpty()
        val uris = (streamed + clipped)
            .filter { it.scheme == ContentResolver.SCHEME_CONTENT }
            .distinct()
        AppShareInbox.offer(text, uris)
    }
}
