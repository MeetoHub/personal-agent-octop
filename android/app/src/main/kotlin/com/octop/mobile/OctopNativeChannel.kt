package com.octop.mobile

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import kotlinx.coroutines.CoroutineScope
import androidx.health.connect.client.PermissionController
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.octop.mobile.core.app.AppDeepLink
import com.octop.mobile.core.app.AppShareInbox
import com.octop.mobile.core.auth.DeviceKey
import com.octop.mobile.core.model.AgendaItem
import com.octop.mobile.core.notify.AgendaReminders
import com.octop.mobile.core.notify.TaskNotifier
import com.octop.mobile.core.phone.PhoneControlPrefs
import com.octop.mobile.core.system.PhoneLink
import com.octop.mobile.core.system.SystemBridge
import com.wangzan101.mika.cap.phone.PhoneControlRuntime
import com.wangzan101.mika.cap.phone.PhoneServices
import com.wangzan101.mika.core.shell.BuiltinShellFailure
import com.wangzan101.mika.core.shell.BuiltinShellStatus
import com.octop.mobile.core.auth.TokenStore
import com.octop.mobile.core.system.HealthConnectSource
import com.octop.mobile.core.system.LocalWeather
import com.octop.mobile.core.system.StepCounter
import com.octop.mobile.core.system.UsageStatsSource
import com.octop.mobile.core.system.WeatherCache
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Dart 与 Android 系统能力之间的薄通道；密钥始终留在原生。 */
object OctopNativeChannel {
    private const val NAME = "octop/native"
    private const val WEATHER_PERMISSION_REQ = 2001
    private const val ACTIVITY_PERMISSION_REQ = 2002
    private var weatherPermissionResult: MethodChannel.Result? = null
    private var activityPermissionResult: MethodChannel.Result? = null

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        when (requestCode) {
            WEATHER_PERMISSION_REQ -> {
                weatherPermissionResult?.success(granted)
                weatherPermissionResult = null
            }
            ACTIVITY_PERMISSION_REQ -> {
                activityPermissionResult?.success(granted)
                activityPermissionResult = null
            }
        }
    }

    fun register(
        activity: Activity,
        engine: FlutterEngine,
        healthPermissions: androidx.activity.result.ActivityResultLauncher<Set<String>>? = null,
    ) {
        val pip = PipTextureBridge(activity, engine)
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
                        val ms = (call.argument<Int>("ms") ?: 8).coerceAtLeast(1)
                        runCatching {
                            val vibrator = if (Build.VERSION.SDK_INT >= 31) {
                                val manager = activity.getSystemService(
                                    android.content.Context.VIBRATOR_MANAGER_SERVICE
                                ) as? android.os.VibratorManager
                                manager?.defaultVibrator
                            } else {
                                @Suppress("DEPRECATION")
                                activity.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                            }
                            if (vibrator != null && vibrator.hasVibrator()) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    vibrator.vibrate(
                                        VibrationEffect.createOneShot(ms.toLong(), 120)
                                    )
                                } else {
                                    @Suppress("DEPRECATION")
                                    vibrator.vibrate(ms.toLong())
                                }
                            }
                        }
                        result.success(null)
                    }






                    "agenda.reschedule" -> {
                        val raw = call.argument<List<Map<String, Any>>>("items").orEmpty()
                        val items = raw.mapNotNull { item ->
                            val id = item["id"] as? String ?: return@mapNotNull null
                            AgendaItem(
                                id = id,
                                title = item["title"] as? String ?: "",
                                note = item["note"] as? String ?: "",
                                dueAt = (item["dueAt"] as? Number)?.toLong() ?: 0L,
                                remindAt = (item["remindAt"] as? Number)?.toLong() ?: 0L,
                                done = item["done"] as? Boolean ?: false,
                                assignedBy = item["assignedBy"] as? String ?: "",
                                createdAt = (item["createdAt"] as? Number)?.toLong() ?: 0L
                            )
                        }
                        AgendaReminders.sync(activity, items)
                        result.success(null)
                    }
                    "notify.push" -> {
                        TaskNotifier.notifyPush(
                            activity,
                            call.argument<String>("threadId").orEmpty(),
                            call.argument<String>("title").orEmpty(),
                            call.argument<String>("text").orEmpty()
                        )
                        result.success(null)
                    }

                    "notify.ticket" -> {
                        TaskNotifier.notifyTicket(
                            activity,
                            call.argument<String>("ticketId").orEmpty(),
                            call.argument<String>("title").orEmpty(),
                            call.argument<String>("text").orEmpty()
                        )
                        result.success(null)
                    }

                    "notify.agenda" -> {
                        TaskNotifier.notifyAgenda(
                            activity,
                            call.argument<String>("id").orEmpty(),
                            call.argument<String>("title").orEmpty(),
                            call.argument<String>("text").orEmpty()
                        )
                        result.success(null)
                    }

                    "notify.done" -> {
                        TaskNotifier.notifyDone(
                            activity,
                            call.argument<String>("title").orEmpty(),
                            call.argument<String>("text").orEmpty()
                        )
                        result.success(null)
                    }
                    "app.takePending" -> {
                        val shared = AppShareInbox.consume()
                        val paths = mutableListOf<String>()
                        if (shared != null) {
                            val dir = java.io.File(activity.cacheDir, "share").apply { mkdirs() }
                            shared.uris.forEachIndexed { index, uri ->
                                runCatching {
                                    val name = "share-${System.currentTimeMillis()}-$index"
                                    val file = java.io.File(dir, name)
                                    activity.contentResolver.openInputStream(uri)?.use { input ->
                                        file.outputStream().use { output -> input.copyTo(output) }
                                    }
                                    file.absolutePath
                                }.getOrNull()?.let { paths.add(it) }
                            }
                        }
                        result.success(
                            mapOf(
                                "text" to (shared?.text ?: ""),
                                "paths" to paths,
                                "ticketId" to (AppDeepLink.consume() ?: "")
                            )
                        )
                    }
                    "pip.texture" -> {
                        pip.start()
                        result.success(pip.textureId())
                    }

                    "pip.release" -> {
                        pip.release()
                        result.success(null)
                    }

                    "pip.input" -> {
                        val type = call.argument<String>("type").orEmpty()
                        val x = (call.argument<Number>("x") ?: 0).toFloat()
                        val y = (call.argument<Number>("y") ?: 0).toFloat()
                        val duration = (call.argument<Number>("duration") ?: 200).toLong()
                        val rawPoints = call.argument<List<Map<String, Any>>>("points").orEmpty()
                        val points = rawPoints.mapNotNull { point ->
                            val px = (point["x"] as? Number)?.toFloat()
                            val py = (point["y"] as? Number)?.toFloat()
                            if (px != null && py != null) px to py else null
                        }
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        CoroutineScope(Dispatchers.IO).launch {
                            runCatching {
                                when (type) {
                                    "tap" -> services?.control?.pipInput?.tap(x, y)
                                    "swipe" -> services?.control?.pipInput?.swipe(points, duration)
                                    "back" -> services?.control?.pipInput?.back()
                                }
                            }
                        }
                        result.success(null)
                    }

                    "link.restart" -> {
                        runCatching { PhoneLink.restart() }
                        result.success(null)
                    }

                    "link.stop" -> {
                        runCatching { PhoneLink.stop() }
                        result.success(null)
                    }

                    "phone.shellStatus" -> {
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        val st = services?.shellControl?.status?.value
                        val (text, detail) = when (st) {
                            is BuiltinShellStatus.Running -> "running" to ""
                            is BuiltinShellStatus.Connecting -> "connecting" to ""
                            is BuiltinShellStatus.WirelessDebuggingOff -> "wireless_off" to ""
                            is BuiltinShellStatus.NotPaired -> "not_paired" to ""
                            is BuiltinShellStatus.Failed -> "failed" to (st.reason.name)
                            else -> "unknown" to ""
                        }
                        result.success(mapOf("status" to text, "detail" to detail))
                    }

                    "phone.beginPairing" -> {
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        runCatching { services?.pairing?.begin() }
                        result.success(null)
                    }

                    "phone.retryShell" -> {
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        CoroutineScope(Dispatchers.IO).launch {
                            runCatching { services?.shellControl?.retry() }
                            withContext(Dispatchers.Main) { result.success(null) }
                        }
                    }

                    "phone.unpair" -> {
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        CoroutineScope(Dispatchers.IO).launch {
                            runCatching { services?.shellControl?.unpair() }
                            withContext(Dispatchers.Main) { result.success(null) }
                        }
                    }
                    "phone.status" -> {
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        val st = services?.control?.state?.value
                        val stateText = when (st) {
                            is PhoneControlRuntime.State.Ready -> "ready"
                            is PhoneControlRuntime.State.Starting -> "starting"
                            is PhoneControlRuntime.State.Failed -> "failed"
                            else -> "stopped"
                        }
                        val a11y = runCatching {
                            android.provider.Settings.Secure.getString(
                                activity.contentResolver,
                                android.provider.Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
                            ).orEmpty().contains("MikaAccessibilityService")
                        }.getOrDefault(false)
                        val notifications = Build.VERSION.SDK_INT < 33 ||
                            ContextCompat.checkSelfPermission(
                                activity,
                                Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED
                        result.success(
                            mapOf(
                                "state" to stateText,
                                "stateDetail" to when (st) {
                                    is PhoneControlRuntime.State.Starting -> st.step
                                    is PhoneControlRuntime.State.Failed -> st.reason
                                    else -> ""
                                },
                                "accessibility" to a11y,
                                "allowRouter" to PhoneControlPrefs.allowRouter(activity),
                                "allowForeground" to PhoneControlPrefs.allowForeground(activity),
                                "contacts" to SystemBridge.has(activity, Manifest.permission.READ_CONTACTS),
                                "sms" to SystemBridge.has(activity, Manifest.permission.READ_SMS),
                                "calendar" to SystemBridge.has(activity, Manifest.permission.READ_CALENDAR),
                                "location" to (SystemBridge.has(activity, Manifest.permission.ACCESS_FINE_LOCATION) ||
                                    SystemBridge.has(activity, Manifest.permission.ACCESS_COARSE_LOCATION)),
                                "photos" to if (Build.VERSION.SDK_INT >= 33) {
                                    SystemBridge.has(activity, Manifest.permission.READ_MEDIA_IMAGES)
                                } else {
                                    SystemBridge.has(activity, Manifest.permission.READ_EXTERNAL_STORAGE)
                                },
                                "notifications" to notifications
                            )
                        )
                    }

                    "phone.start" -> {
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        CoroutineScope(Dispatchers.IO).launch {
                            val ok = runCatching { services?.control?.start() }.getOrDefault(false)
                            withContext(Dispatchers.Main) { result.success(ok) }
                        }
                    }

                    "phone.stop" -> {
                        val services = runCatching {
                            PhoneServices.of(activity.applicationContext)
                        }.getOrNull()
                        CoroutineScope(Dispatchers.IO).launch {
                            runCatching { services?.control?.stop() }
                            withContext(Dispatchers.Main) { result.success(null) }
                        }
                    }

                    "phone.setAllowRouter" -> {
                        PhoneControlPrefs.setAllowRouter(
                            activity,
                            call.argument<Boolean>("value") ?: false
                        )
                        result.success(null)
                    }

                    "phone.setAllowForeground" -> {
                        PhoneControlPrefs.setAllowForeground(
                            activity,
                            call.argument<Boolean>("value") ?: false
                        )
                        result.success(null)
                    }

                    "phone.requestDataPermissions" -> {
                        val perms = mutableListOf(
                            Manifest.permission.READ_CONTACTS,
                            Manifest.permission.READ_SMS,
                            Manifest.permission.READ_CALENDAR,
                            Manifest.permission.ACCESS_FINE_LOCATION,
                            Manifest.permission.POST_NOTIFICATIONS
                        )
                        if (Build.VERSION.SDK_INT >= 33) {
                            perms += Manifest.permission.READ_MEDIA_IMAGES
                        } else {
                            perms += Manifest.permission.READ_EXTERNAL_STORAGE
                        }
                        ActivityCompat.requestPermissions(
                            activity,
                            perms.toTypedArray(),
                            1003
                        )
                        result.success(null)
                    }

                    "overlay.granted" -> {
                        result.success(android.provider.Settings.canDrawOverlays(activity))
                    }

                    "overlay.openSettings" -> {
                        runCatching {
                            activity.startActivity(
                                Intent(
                                    android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    android.net.Uri.parse("package:${activity.packageName}")
                                )
                            )
                        }
                        result.success(null)
                    }

                    "phone.openNotificationAccess" -> {
                        runCatching {
                            activity.startActivity(
                                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                            )
                        }
                        result.success(null)
                    }

                    "phone.devFlags" -> {
                        val cr = activity.contentResolver
                        val dev = runCatching {
                            com.wangzan101.mika.cap.phone.setup.DeveloperSettings
                                .developerOptions(cr)
                        }.getOrDefault(false)
                        val wireless = runCatching {
                            com.wangzan101.mika.cap.phone.setup.DeveloperSettings
                                .wirelessDebugging(cr)
                        }.getOrDefault(false)
                        result.success(
                            mapOf(
                                "developerOptions" to dev,
                                "wirelessDebugging" to wireless
                            )
                        )
                    }

                    "phone.openWirelessDebugging" -> {
                        runCatching {
                            val page = com.wangzan101.mika.cap.phone.setup.DeveloperSettings
                                .wirelessDebuggingPage().first()
                            activity.startActivity(page)
                        }
                        result.success(null)
                    }

                    "phone.openAccessibility" -> {
                        runCatching {
                            activity.startActivity(
                                Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS)
                            )
                        }
                        result.success(null)
                    }

                    "phone.openDeveloperSettings" -> {
                        runCatching {
                            activity.startActivity(
                                Intent(android.provider.Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
                            )
                        }
                        result.success(null)
                    }
                    "weather.now" -> CoroutineScope(Dispatchers.IO).launch(Dispatchers.IO) {
                        val granted = LocalWeather.hasPermission(activity)
                        val cached = runCatching { WeatherCache.cached(activity) }.getOrNull()
                        val fresh = if (granted) {
                            runCatching { WeatherCache.refreshIfNeeded(activity) }.getOrNull()
                        } else {
                            null
                        }
                        val now = fresh ?: cached
                        withContext(Dispatchers.Main) {
                            result.success(
                                mapOf(
                                    "granted" to granted,
                                    "place" to (now?.place ?: ""),
                                    "tempC" to (now?.tempC ?: 0),
                                    "text" to (now?.text ?: ""),
                                    "emoji" to (now?.emoji ?: ""),
                                    "highC" to now?.highC,
                                    "lowC" to now?.lowC
                                )
                            )
                        }
                    }

                    "weather.request" -> {
                        if (LocalWeather.hasPermission(activity)) {
                            result.success(true)
                        } else {
                            weatherPermissionResult = result
                            ActivityCompat.requestPermissions(
                                activity,
                                arrayOf(
                                    Manifest.permission.ACCESS_FINE_LOCATION,
                                    Manifest.permission.ACCESS_COARSE_LOCATION
                                ),
                                WEATHER_PERMISSION_REQ
                            )
                        }
                    }

                    "health.granted" -> CoroutineScope(Dispatchers.IO).launch(Dispatchers.IO) {
                        val list = runCatching {
                            HealthConnectSource.grantedPermissions(activity).toList()
                        }.getOrDefault(emptyList())
                        withContext(Dispatchers.Main) { result.success(list) }
                    }

                    "health.openSettings" -> {
                        runCatching {
                            activity.startActivity(HealthConnectSource.settingsIntent(activity))
                        }
                        result.success(null)
                    }

                    "health.install" -> {
                        runCatching {
                            val market = Intent(
                                Intent.ACTION_VIEW,
                                android.net.Uri.parse(
                                    "market://details?id=com.google.android.apps.healthdata"
                                )
                            )
                            if (market.resolveActivity(activity.packageManager) != null) {
                                activity.startActivity(market)
                            } else {
                                activity.startActivity(
                                    Intent(
                                        Intent.ACTION_VIEW,
                                        android.net.Uri.parse(
                                            "https://play.google.com/store/apps/details?id=com.google.android.apps.healthdata"
                                        )
                                    )
                                )
                            }
                        }
                        result.success(null)
                    }

                    "health.activityGranted" -> {
                        val ok = ContextCompat.checkSelfPermission(
                            activity,
                            Manifest.permission.ACTIVITY_RECOGNITION
                        ) == PackageManager.PERMISSION_GRANTED
                        result.success(ok)
                    }

                    "health.requestActivity" -> {
                        if (ContextCompat.checkSelfPermission(
                                activity,
                                Manifest.permission.ACTIVITY_RECOGNITION
                            ) == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                        } else {
                            activityPermissionResult = result
                            ActivityCompat.requestPermissions(
                                activity,
                                arrayOf(Manifest.permission.ACTIVITY_RECOGNITION),
                                ACTIVITY_PERMISSION_REQ
                            )
                        }
                    }

                    "health.status" -> CoroutineScope(Dispatchers.IO).launch(Dispatchers.IO) {
                        val availability = HealthConnectSource.availability(activity)
                        val granted = runCatching {
                            HealthConnectSource.grantedPermissions(activity).size
                        }.getOrDefault(0)
                        val total = HealthConnectSource.allPermissions().size
                        val usage = UsageStatsSource.hasAccess(activity)
                        withContext(Dispatchers.Main) {
                            result.success(
                                mapOf(
                                    "availability" to availability,
                                    "granted" to granted,
                                    "total" to total,
                                    "usageAccess" to usage
                                )
                            )
                        }
                    }

                    "health.daily" -> {
                        val days = call.argument<Int>("days") ?: 8
                        val includeToday = call.argument<Boolean>("includeToday") ?: true
                        CoroutineScope(Dispatchers.IO).launch(Dispatchers.IO) {
                            val json = runCatching {
                                HealthConnectSource.daily(activity, days, includeToday)
                            }.getOrNull()?.toString() ?: ""
                            withContext(Dispatchers.Main) { result.success(json) }
                        }
                    }

                    "usage.daily" -> {
                        val days = call.argument<Int>("days") ?: 8
                        val includeToday = call.argument<Boolean>("includeToday") ?: true
                        CoroutineScope(Dispatchers.IO).launch(Dispatchers.IO) {
                            val json = runCatching {
                                UsageStatsSource.daily(activity, days, includeToday)
                            }.getOrNull()?.toString() ?: ""
                            withContext(Dispatchers.Main) { result.success(json) }
                        }
                    }

                    "health.stepsToday" -> CoroutineScope(Dispatchers.IO).launch(Dispatchers.IO) {
                        val today = runCatching { StepCounter.readToday(activity) }.getOrNull()
                        withContext(Dispatchers.Main) {
                            result.success(
                                today?.let {
                                    mapOf(
                                        "steps" to it.steps,
                                        "since" to it.since,
                                        "source" to it.source
                                    )
                                }
                            )
                        }
                    }

                    "health.stepSources" -> {
                        val days = call.argument<Int>("days") ?: 90
                        CoroutineScope(Dispatchers.IO).launch {
                            val json = runCatching {
                                HealthConnectSource.stepSources(activity, days)
                            }.getOrNull()?.toString() ?: ""
                            withContext(Dispatchers.Main) { result.success(json) }
                        }
                    }

                    "health.requestPermissions" -> {
                        val status = HealthConnectSource.availability(activity)
                        if (status != "available") {
                            // 设备没有/需要更新 Health Connect，交给 Dart 去引导安装
                            result.error("health_unavailable", status, null)
                        } else if (healthPermissions != null) {
                            // 正确姿势：ComponentActivity 的 ActivityResultRegistry
                            runCatching {
                                healthPermissions.launch(HealthConnectSource.allPermissions())
                            }.onSuccess {
                                result.success(true)
                            }.onFailure {
                                result.error(
                                    "health_permission",
                                    it.message ?: it.javaClass.simpleName,
                                    null
                                )
                            }
                        } else {
                            // 兜底（理论上不会走到）：普通 Activity 启动
                            runCatching {
                                val contract =
                                    PermissionController.createRequestPermissionResultContract()
                                val intent = contract.createIntent(
                                    activity,
                                    HealthConnectSource.allPermissions()
                                )
                                activity.startActivity(intent)
                            }.onSuccess {
                                result.success(true)
                            }.onFailure {
                                result.error(
                                    "health_permission",
                                    it.message ?: it.javaClass.simpleName,
                                    null
                                )
                            }
                        }
                    }

                    "usage.openSettings" -> {
                        runCatching {
                            activity.startActivity(
                                Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                            )
                        }
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
