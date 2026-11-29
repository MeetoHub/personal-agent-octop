package com.octop.mobile.core.system

import android.Manifest
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.provider.Settings
import android.util.Log
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.coroutines.resume

/**
 * 手机自带计步器（TYPE_STEP_COUNTER）的今日步数。
 *
 * 传感器给的是「开机以来」或「今天以来」的累计值，不同厂商不一样。这里自己存基线：
 * 同一天内用当前值减当天起点；跨天时尽量用昨晚最后一次读数当午夜基线。
 * 前台服务每 30 分钟采样一次，所以午夜前后会有一次接近真实的基线。
 *
 * Health Connect 有步数时优先用它；这里只在没有 Health Connect 数据时兜底。
 */
object StepCounter {

    private const val TAG = "StepCounter"
    private const val PREFS = "octop_step_counter"
    private const val KEY_DAY = "day"
    private const val KEY_DAY_START = "day_start"
    private const val KEY_LAST_COUNTER = "last_counter"
    private const val KEY_LAST_AT = "last_at"
    private const val KEY_HISTORY = "history"
    private const val MAX_HISTORY = 14

    /** vivo 系统健康服务把今日步数写在这个系统设置项里（只读）。 */
    private const val VIVO_STEPS_KEY = "vivo_settings_realtime_steps"
    private const val KEY_VIVO_DAY = "vivo_day"
    private const val KEY_VIVO_VALUE = "vivo_value"

    /** 第一次读时计数小于这个值，就当作「每天归零」的计步器，而不是开机累计。 */
    private const val DAILY_RESET_HINT = 1000L

    private val lock = Mutex()

    data class Today(val steps: Long, val since: Long, val source: String)

    suspend fun readToday(ctx: Context): Today? = lock.withLock {
        val zone = ZoneId.systemDefault()
        val today = LocalDate.now(zone)
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        // vivo 系统健康服务直接给今日步数，口径就是 00:00 到现在，优先用它
        vivoSteps(ctx)?.let { steps ->
            val lastDay = prefs.getString(KEY_VIVO_DAY, null)
            val lastValue = prefs.getLong(KEY_VIVO_VALUE, -1L)
            if (lastDay != null && lastDay != today.toString() && lastValue >= 0) {
                saveHistory(prefs, lastDay, lastValue)
            }
            prefs.edit()
                .putString(KEY_VIVO_DAY, today.toString())
                .putLong(KEY_VIVO_VALUE, steps)
                .apply()
            Log.i(TAG, "vivo today=$steps day=$today")
            return@withLock Today(
                steps = steps,
                since = today.atStartOfDay(zone).toInstant().toEpochMilli(),
                source = "vivo_system",
            )
        }

        val counterRaw = readCounter(ctx)?.toLong()
        val now = System.currentTimeMillis()
        if (counterRaw == null) {
            // 计步器只在「步数变化」时上报；站着不动时 2.5 秒可能收不到事件。
            // 同一天已经有基线时，用上一次读数给出近似值，别直接返回空。
            val lastDay = prefs.getString(KEY_DAY, null)
            val lastStart = prefs.getLong(KEY_DAY_START, -1L)
            val lastCounter = prefs.getLong(KEY_LAST_COUNTER, -1L)
            val lastAt = prefs.getLong(KEY_LAST_AT, 0L)
            if (lastDay == today.toString() && lastStart >= 0 && lastCounter >= lastStart) {
                return@withLock Today(
                    (lastCounter - lastStart).coerceAtLeast(0L),
                    lastAt,
                    "sensor_estimate"
                )
            }
            return@withLock null
        }
        val counter = counterRaw
        val last = prefs.getLong(KEY_LAST_COUNTER, -1L)
        val lastAt = prefs.getLong(KEY_LAST_AT, 0L)
        var day = prefs.getString(KEY_DAY, null)
        var dayStart = prefs.getLong(KEY_DAY_START, -1L)

        val reset = last >= 0 && counter < last
        val dayChanged = day != today.toString()

        when {
            reset && dayChanged -> {
                // 计步器在新的一天归零（部分厂商这样），或者今天重启过
                saveHistory(prefs, day, last - dayStart)
                day = today.toString()
                dayStart = 0
            }

            reset -> {
                // 同一天里归零：多半是重启，今天从 0 重新算
                day = today.toString()
                dayStart = 0
            }

            dayChanged || dayStart < 0 -> {
                saveHistory(prefs, day, last - dayStart)
                val lastZoned = if (lastAt > 0) Instant.ofEpochMilli(lastAt).atZone(zone) else null
                val lateYesterday = lastZoned != null &&
                    lastZoned.toLocalDate() == today.minusDays(1) &&
                    lastZoned.hour >= 21
                dayStart = when {
                    // 第一次读、计数很小：大概率是每天归零的计步器
                    last < 0L && counter < DAILY_RESET_HINT -> 0L
                    lateYesterday && last in 0L..counter -> last
                    else -> counter
                }
                day = today.toString()
            }
        }

        val steps = (counter - dayStart).coerceAtLeast(0L)
        val since = if (dayStart == last && last >= 0L) lastAt else now
        prefs.edit()
            .putString(KEY_DAY, day)
            .putLong(KEY_DAY_START, dayStart)
            .putLong(KEY_LAST_COUNTER, counter)
            .putLong(KEY_LAST_AT, now)
            .apply()
        Log.i(
            TAG,
            "today=$steps counter=$counter start=$dayStart last=$last reset=$reset dayChanged=$dayChanged",
        )
        Today(steps, since, "sensor_estimate")
    }

    /** vivo 的系统设置项；其他品牌返回 null，走硬件计步器兜底。 */
    private fun vivoSteps(ctx: Context): Long? = runCatching {
        Settings.System.getString(ctx.contentResolver, VIVO_STEPS_KEY)
            ?.trim()
            ?.toLongOrNull()
    }.getOrNull()?.takeIf { it >= 0 }

    /** 之前记下的每日估算，日期 -> 步数。 */
    fun history(ctx: Context): Map<String, Long> {
        val obj = readHistory(prefs(ctx))
        return obj.keys().asSequence().associateWith { obj.optLong(it) }
    }

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun readHistory(prefs: android.content.SharedPreferences): JSONObject =
        prefs.getString(KEY_HISTORY, null)
            ?.let { runCatching { JSONObject(it) }.getOrNull() }
            ?: JSONObject()

    private fun saveHistory(prefs: android.content.SharedPreferences, day: String?, total: Long) {
        if (day.isNullOrBlank() || total <= 0) return
        val obj = readHistory(prefs)
        obj.put(day, total)
        val keys = obj.keys().asSequence().sorted().toList()
        if (keys.size > MAX_HISTORY) {
            keys.take(keys.size - MAX_HISTORY).forEach { obj.remove(it) }
        }
        prefs.edit().putString(KEY_HISTORY, obj.toString()).apply()
    }

    private suspend fun readCounter(ctx: Context): Float? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            !SystemBridge.has(ctx, Manifest.permission.ACTIVITY_RECOGNITION)
        ) {
            return null
        }
        val manager = ctx.getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return null
        val sensor = manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) ?: return null
        return withTimeoutOrNull(2_500) {
            suspendCancellableCoroutine<Float> { cont ->
                val listener = object : SensorEventListener {
                    override fun onSensorChanged(event: SensorEvent) {
                        manager.unregisterListener(this)
                        if (cont.isActive) cont.resume(event.values.firstOrNull() ?: 0f)
                    }

                    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
                }
                manager.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL)
                cont.invokeOnCancellation { manager.unregisterListener(listener) }
            }
        }
    }
}
