package com.octop.mobile

import android.app.Activity
import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import com.octop.mobile.core.auth.DeviceKey
import com.octop.mobile.core.auth.TokenStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Dart 与 Android 系统能力之间的薄通道；密钥始终留在原生。 */
object OctopNativeChannel {
    private const val NAME = "octop/native"

    fun register(activity: Activity, engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceKey.publicKey" -> runCatching {
                        DeviceKey.publicKeyDerBase64()
                    }.onSuccess(result::success)
                        .onFailure { result.error("device_key", it.message, null) }

                    "deviceKey.sign" -> {
                        val text = call.argument<String>("text").orEmpty()
                        runCatching { DeviceKey.signBase64(text) }
                            .onSuccess(result::success)
                            .onFailure { result.error("device_key", it.message, null) }
                    }

                    "deviceKey.signRequest" -> {
                        val method = call.argument<String>("method").orEmpty()
                        val path = call.argument<String>("pathWithQuery").orEmpty()
                        val timestamp = call.argument<Number>("timestamp")?.toLong() ?: 0L
                        val nonce = call.argument<String>("nonce").orEmpty()
                        runCatching {
                            DeviceKey.signRequest(method, path, timestamp, nonce)
                        }.onSuccess(result::success)
                            .onFailure { result.error("device_key", it.message, null) }
                    }

                    "token.snapshot" -> result.success(
                        mapOf(
                            "appKey" to (TokenStore.appKey() ?: ""),
                            "keyId" to TokenStore.keyId(),
                            "endpoint" to TokenStore.endpoint(),
                            "deviceInfo" to TokenStore.deviceInfo(),
                            "bridgeToken" to TokenStore.bridgeToken(),
                            "bridgeEnabled" to TokenStore.bridgeEnabled()
                        )
                    )

                    "token.saveAppKey" -> {
                        TokenStore.saveAppKey(
                            appKey = call.argument<String>("appKey").orEmpty(),
                            keyId = call.argument<String>("keyId").orEmpty(),
                            baseUrl = call.argument<String>("baseUrl").orEmpty(),
                            deviceInfo = call.argument<String>("deviceInfo").orEmpty()
                        )
                        result.success(null)
                    }

                    "token.setEndpoint" -> {
                        TokenStore.setEndpoint(call.argument<String>("endpoint").orEmpty())
                        result.success(null)
                    }

                    "token.clearAppKey" -> {
                        TokenStore.clearAppKey()
                        result.success(null)
                    }

                    "platform.deviceInfo" -> result.success(
                        mapOf(
                            "name" to (Build.MODEL?.trim().orEmpty().ifBlank { "Android" }),
                            "model" to Build.MODEL.orEmpty(),
                            "manufacturer" to Build.MANUFACTURER.orEmpty(),
                            "os" to "Android ${Build.VERSION.RELEASE}",
                            "sdk" to Build.VERSION.SDK_INT
                        )
                    )

                    "themePrefs.get" -> {
                        val prefs = activity.getSharedPreferences("octop_ui", Context.MODE_PRIVATE)
                        result.success(
                            mapOf(
                                "theme" to prefs.getString("theme", null),
                                "palette" to prefs.getString("octop:ui-palette", null)
                            )
                        )
                    }

                    "themePrefs.set" -> {
                        activity.getSharedPreferences("octop_ui", Context.MODE_PRIVATE)
                            .edit()
                            .putString("theme", call.argument<String>("theme"))
                            .putString("octop:ui-palette", call.argument<String>("palette"))
                            .apply()
                        result.success(null)
                    }

                    "vibrate" -> {
                        val ms = call.argument<Int>("ms") ?: 5
                        runCatching {
                            val v = activity.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                            if (v != null) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    v.vibrate(
                                        VibrationEffect.createOneShot(
                                            ms.toLong(),
                                            VibrationEffect.DEFAULT_AMPLITUDE
                                        )
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    v.vibrate(ms.toLong())
                                }
                            }
                        }
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
