package com.octop.mobile.core.system

import android.Manifest
import android.content.Context
import android.location.LocationManager
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import org.json.JSONArray
import org.json.JSONObject

/**
 * 反向通道的工具实现：NAS 下发 tool_call，这里翻成对本机系统 API 的只读查询。
 *
 * 第一批只读，刻意不含任何写操作（发短信、闹钟、点按都不在这里）。
 * 权限缺失时返回 `permission_denied` 而不是空数据——空数据会让 agent 误以为"真的没有"，
 * 明确报错它才知道该让用户去授权。
 */
object PhoneTools {

    const val CONTACTS_SEARCH = "contacts.search"
    const val SMS_RECENT = "sms.recent"
    const val CALENDAR_TODAY = "calendar.today"
    const val LOCATION_CURRENT = "location.current"
    const val PHOTOS_RECENT = "photos.recent"
    const val NOTIFICATIONS_RECENT = "notifications.recent"
    const val WEATHER_FORECAST = "weather.forecast"
    const val ALARM_SET = "alarm.set"
    const val ALARM_OPEN = "alarm.open"
    const val HEALTH_SUMMARY = "health.summary"
    const val HEALTH_DAILY = "health.daily"
    const val USAGE_DAILY = "usage.daily"

    /** 本机已实现的能力。hello 时上报给 NAS，没实现的不报，NAS 侧会据此判断可用性。 */
    val SUPPORTED: List<String> = listOf(
        CONTACTS_SEARCH,
        SMS_RECENT,
        CALENDAR_TODAY,
        LOCATION_CURRENT,
        PHOTOS_RECENT,
        NOTIFICATIONS_RECENT,
        WEATHER_FORECAST,
        ALARM_SET,
        ALARM_OPEN,
        HEALTH_SUMMARY,
        HEALTH_DAILY,
        USAGE_DAILY,
    ) + PhoneControlTools.TOOLS + PhoneForegroundTools.TOOLS

    fun call(ctx: Context, tool: String, args: JSONObject): JSONObject = try {
        when (tool) {
            CONTACTS_SEARCH -> contacts(ctx, args)
            SMS_RECENT -> sms(ctx, args)
            CALENDAR_TODAY -> calendar(ctx, args)
            LOCATION_CURRENT -> location(ctx)
            PHOTOS_RECENT -> photos(ctx, args)
            NOTIFICATIONS_RECENT -> notifications(ctx, args)
            ALARM_SET -> alarm(ctx, args)
            ALARM_OPEN -> openAlarms(ctx)
            else -> fail("unsupported")
        }
    } catch (e: Exception) {
        fail(e.message ?: "internal_error")
    }

    private fun contacts(ctx: Context, args: JSONObject): JSONObject {
        if (!SystemBridge.has(ctx, Manifest.permission.READ_CONTACTS)) {
            return fail("permission_denied")
        }
        val query = args.optString("query", "")
        val limit = args.optInt("limit", 20).coerceIn(1, 50)
        val arr = JSONArray()
        SystemBridge.contacts(ctx, query, limit).forEach {
            arr.put(JSONObject().put("name", it.name).put("phone", it.phone))
        }
        return ok(JSONObject().put("contacts", arr))
    }

    private fun sms(ctx: Context, args: JSONObject): JSONObject {
        if (!SystemBridge.has(ctx, Manifest.permission.READ_SMS)) {
            return fail("permission_denied")
        }
        val limit = args.optInt("limit", 20).coerceIn(1, 50)
        val hours = args.optInt("hours", 72).coerceIn(1, 720)
        val since = System.currentTimeMillis() - hours * 3_600_000L
        val arr = JSONArray()
        SystemBridge.recentSms(ctx, limit)
            .filter { it.atMillis >= since }
            .forEach {
                arr.put(
                    JSONObject()
                        .put("address", it.address)
                        .put("body", it.body)
                        .put("at", it.atMillis)
                        .put("incoming", it.incoming)
                )
            }
        return ok(JSONObject().put("messages", arr))
    }

    private fun calendar(ctx: Context, args: JSONObject): JSONObject {
        if (!SystemBridge.has(ctx, Manifest.permission.READ_CALENDAR)) {
            return fail("permission_denied")
        }
        // 只看今天：NAS 那边的工具叫 calendar.today，跨天的日程不归它管
        val arr = JSONArray()
        SystemBridge.upcomingEvents(ctx, days = 1, limit = 20).forEach {
            arr.put(
                JSONObject()
                    .put("title", it.title)
                    .put("start", it.startMillis)
                    .put("end", it.endMillis)
                    .put("location", it.location ?: "")
            )
        }
        return ok(JSONObject().put("events", arr))
    }


    /**
     * 定闹钟：走系统的 AlarmClock 意图，不是无障碍、也不是自己弹通知。
     *
     * SET_ALARM 是普通权限，安装即授予；SKIP_UI 让时钟 App 直接建好闹钟，
     * 个别厂商会忽略 SKIP_UI 打开编辑页，这一步只能由用户在系统界面上确认。
     */
    private fun alarm(ctx: Context, args: JSONObject): JSONObject {
        val hour = args.optInt("hour", -1)
        val minute = args.optInt("minute", -1)
        if (hour !in 0..23 || minute !in 0..59) return fail("invalid_time")
        val label = args.optString("label", "")

        val intent = android.content.Intent(android.provider.AlarmClock.ACTION_SET_ALARM).apply {
            putExtra(android.provider.AlarmClock.EXTRA_HOUR, hour)
            putExtra(android.provider.AlarmClock.EXTRA_MINUTES, minute)
            if (label.isNotBlank()) putExtra(android.provider.AlarmClock.EXTRA_MESSAGE, label)
            putExtra(android.provider.AlarmClock.EXTRA_SKIP_UI, true)
            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        val days = args.optJSONArray("days")
        if (days != null && days.length() > 0) {
            val list = ArrayList<Int>(days.length())
            for (i in 0 until days.length()) list.add(days.optInt(i))
            intent.putIntegerArrayListExtra(android.provider.AlarmClock.EXTRA_DAYS, list)
        }
        if (intent.resolveActivity(ctx.packageManager) == null) return fail("no_alarm_app")
        return try {
            ctx.startActivity(intent)
            ok(
                JSONObject()
                    .put("hour", hour)
                    .put("minute", minute)
                    .put("label", label)
            )
        } catch (e: Exception) {
            fail(e.message ?: "could_not_open_alarm")
        }
    }


    /** 打开系统时钟的闹钟列表（Android 没有公开的"列出/删除闹钟"接口）。 */
    private fun openAlarms(ctx: Context): JSONObject {
        val intent = android.content.Intent(android.provider.AlarmClock.ACTION_SHOW_ALARMS).apply {
            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (intent.resolveActivity(ctx.packageManager) == null) return fail("no_alarm_app")
        return try {
            ctx.startActivity(intent)
            ok(JSONObject().put("opened", true))
        } catch (e: Exception) {
            fail(e.message ?: "could_not_open_clock")
        }
    }

    private fun location(ctx: Context): JSONObject {
        val fine = SystemBridge.has(ctx, Manifest.permission.ACCESS_FINE_LOCATION)
        val coarse = SystemBridge.has(ctx, Manifest.permission.ACCESS_COARSE_LOCATION)
        if (!fine && !coarse) return fail("permission_denied")
        val manager = ctx.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: return fail("unsupported")
        // 只取系统缓存的最后位置：不主动发起定位，避免唤醒耗电，也不用等卫星
        val last = runCatching {
            manager.getLastKnownLocation(LocationManager.GPS_PROVIDER)
                ?: manager.getLastKnownLocation(LocationManager.NETWORK_PROVIDER)
                ?: manager.getLastKnownLocation(LocationManager.PASSIVE_PROVIDER)
        }.getOrNull() ?: return fail("no_last_location")
        return ok(
            JSONObject()
                .put("lat", last.latitude)
                .put("lon", last.longitude)
                .put("accuracy", last.accuracy.toDouble())
                .put("at", last.time)
        )
    }

    private fun photos(ctx: Context, args: JSONObject): JSONObject {
        val permission = if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.READ_MEDIA_IMAGES
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        if (!SystemBridge.has(ctx, permission)) return fail("permission_denied")
        val limit = args.optInt("limit", 20).coerceIn(1, 50)
        val projection = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DISPLAY_NAME,
            MediaStore.Images.Media.DATE_TAKEN,
            MediaStore.Images.Media.SIZE,
        )
        val arr = JSONArray()
        ctx.contentResolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            projection,
            null,
            null,
            "${MediaStore.Images.Media.DATE_TAKEN} DESC",
        )?.use { cursor ->
            while (cursor.moveToNext() && arr.length() < limit) {
                arr.put(
                    JSONObject()
                        .put("id", cursor.getLong(0))
                        .put("name", cursor.getString(1) ?: "")
                        .put("takenAt", cursor.getLong(2))
                        .put("size", cursor.getLong(3))
                )
            }
        }
        return ok(JSONObject().put("photos", arr))
    }

    private fun notifications(ctx: Context, args: JSONObject): JSONObject {
        if (!notificationAccessEnabled(ctx)) return fail("permission_denied")
        val limit = args.optInt("limit", 20).coerceIn(1, 50)
        val arr = JSONArray()
        NotificationLog.recent(limit).forEach { arr.put(it) }
        return ok(JSONObject().put("notifications", arr))
    }

    /** 通知使用权不是运行时权限，只能查系统里的已授权列表。 */
    private fun notificationAccessEnabled(ctx: Context): Boolean {
        val enabled = Settings.Secure.getString(
            ctx.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        return enabled.split(':').any { it.contains(ctx.packageName) }
    }

    private fun ok(data: JSONObject): JSONObject = JSONObject().put("ok", true).put("data", data)

    private fun fail(code: String): JSONObject = JSONObject().put("ok", false).put("error", code)
}
