package com.octop.mobile.core.system

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.os.Build
import android.os.Process
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * 用机情况：亮屏时长、解锁次数、各 App 前台时长、深夜使用。
 *
 * 数据来自 UsageStatsManager，需要用户在系统设置里打开「使用情况访问」——
 * 这是特殊访问权限，不能像通讯录那样弹运行时授权框，只能跳设置页让用户手动开。
 *
 * 按自然日回查历史，所以手机不需要常驻采样；NAS 每天来要一次即可。
 */
object UsageStatsSource {

    /** 深夜窗口：前一天 23:00 到当天 06:00（归到醒来那天）。 */
    const val LATE_NIGHT_START_HOUR = 23
    const val LATE_NIGHT_END_HOUR = 6

    private const val HOUR_MS = 3_600_000L

    /** 单次最多回查 14 天，事件量再大就慢得不值得了。 */
    private const val MAX_DAYS = 14

    private val dayFormat = SimpleDateFormat("yyyy-MM-dd", Locale.US)

    fun hasAccess(ctx: Context): Boolean {
        val appOps = ctx.getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager ?: return false
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                ctx.packageName,
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                ctx.packageName,
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    fun daily(ctx: Context, days: Int, includeToday: Boolean = false): JSONObject {
        if (!hasAccess(ctx)) return fail("permission_denied")
        val n = days.coerceIn(1, MAX_DAYS)
        val newest = if (includeToday) 0 else 1
        val oldest = if (includeToday) n - 1 else n
        val arr = JSONArray()
        for (offset in oldest downTo newest) arr.put(oneDay(ctx, offset))
        return ok(JSONObject().put("days", arr).put("today_included", includeToday))
    }

    private fun oneDay(ctx: Context, offset: Int): JSONObject {
        val cal = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, -offset)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val start = cal.timeInMillis
        cal.add(Calendar.DAY_OF_YEAR, 1)
        val end = if (offset == 0) minOf(cal.timeInMillis, System.currentTimeMillis()) else cal.timeInMillis

        val manager = ctx.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
        val entry = JSONObject().put("date", dayFormat.format(cal.timeInMillis - 1))
            .put("partial", offset == 0)
            .put("screen_on_minutes", 0)
            .put("unlock_count", 0)
            .put("late_night_minutes", 0)
            .put("first_unlock", 0L)
            .put("last_active", 0L)
            .put("top_apps", JSONArray())
            .put("app_count", 0)
        if (manager == null) return entry

        val events = manager.queryEvents(start, end)
        val event = UsageEvents.Event()
        val appStart = HashMap<String, Long>()
        val appMs = HashMap<String, Long>()
        var screenOnAt = -1L
        var screenMs = 0L
        var unlocks = 0
        var firstUnlock = 0L
        var lastActive = 0L

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val ts = event.timeStamp
            val pkg = event.packageName
            when (event.eventType) {
                UsageEvents.Event.SCREEN_INTERACTIVE -> {
                    if (screenOnAt < 0) screenOnAt = ts
                }

                UsageEvents.Event.SCREEN_NON_INTERACTIVE -> {
                    if (screenOnAt >= 0) {
                        screenMs += (ts - screenOnAt).coerceAtLeast(0)
                        screenOnAt = -1
                    }
                }

                UsageEvents.Event.KEYGUARD_HIDDEN -> {
                    unlocks += 1
                    if (firstUnlock == 0L) firstUnlock = ts
                    if (ts > lastActive) lastActive = ts
                }

                // API 29 起叫 ACTIVITY_RESUMED/PAUSED，更早叫 MOVE_TO_FOREGROUND/BACKGROUND，
                // 但底层数值相同（1/2），minSdk 28 上直接用新常量判断也成立。
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    if (!pkg.isNullOrBlank()) appStart[pkg] = ts
                    if (ts > lastActive) lastActive = ts
                }

                UsageEvents.Event.ACTIVITY_PAUSED -> {
                    if (!pkg.isNullOrBlank()) {
                        val began = appStart.remove(pkg)
                        if (began != null) {
                            appMs[pkg] = (appMs[pkg] ?: 0L) + (ts - began).coerceAtLeast(0)
                        }
                    }
                }
            }
        }

        // 跨天还留在前台的 App，按当天剩余时间补上
        for ((pkg, began) in appStart) {
            appMs[pkg] = (appMs[pkg] ?: 0L) + (end - began).coerceAtLeast(0)
        }
        if (screenOnAt >= 0) {
            screenMs += (end - screenOnAt).coerceAtLeast(0)
        }
        val lateNightMs = lateNightMillis(manager, start, end)

        val top = appMs.entries
            .sortedByDescending { it.value }
            .take(10)
            .map { (pkg, ms) ->
                JSONObject()
                    .put("package", pkg)
                    .put("label", label(ctx, pkg))
                    .put("minutes", ms / 60_000L)
            }
        val topArray = JSONArray().also { arr -> top.forEach { arr.put(it) } }

        return entry
            .put("screen_on_minutes", screenMs / 60_000L)
            .put("unlock_count", unlocks)
            .put("late_night_minutes", lateNightMs / 60_000L)
            .put("first_unlock", firstUnlock)
            .put("last_active", lastActive)
            .put("top_apps", topArray)
            .put("app_count", appMs.size)
    }

    /**
     * 深夜使用：前一天 23:00 到当天 06:00 的亮屏时长。
     * 按「醒来那天」归属，所以顶部卡片在白天看到的是昨晚到今早这一整段。
     */
    private fun lateNightMillis(
        manager: UsageStatsManager,
        dayStart: Long,
        dayEnd: Long,
    ): Long {
        val nightStart = dayStart - HOUR_MS
        val nightEnd = minOf(
            dayStart + LATE_NIGHT_END_HOUR * HOUR_MS,
            dayEnd,
            System.currentTimeMillis(),
        )
        if (nightEnd <= nightStart) return 0
        // 多往前看 4 小时：如果屏幕在 23:00 前就亮着，需要拿到那个 SCREEN_INTERACTIVE 事件
        val events = manager.queryEvents(nightStart - 4 * HOUR_MS, nightEnd)
        val event = UsageEvents.Event()
        var screenOnAt = -1L
        var total = 0L
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            when (event.eventType) {
                UsageEvents.Event.SCREEN_INTERACTIVE -> {
                    if (screenOnAt < 0) screenOnAt = event.timeStamp
                }

                UsageEvents.Event.SCREEN_NON_INTERACTIVE -> {
                    if (screenOnAt >= 0) {
                        total += overlapOf(screenOnAt, event.timeStamp, nightStart, nightEnd)
                        screenOnAt = -1
                    }
                }
            }
        }
        if (screenOnAt >= 0) {
            total += overlapOf(screenOnAt, nightEnd, nightStart, nightEnd)
        }
        return total
    }

    private fun overlapOf(aStart: Long, aEnd: Long, bStart: Long, bEnd: Long): Long =
        (minOf(aEnd, bEnd) - maxOf(aStart, bStart)).coerceAtLeast(0)

    private fun label(ctx: Context, pkg: String): String = runCatching {
        val pm = ctx.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    }.getOrDefault(pkg)

    private fun ok(data: JSONObject): JSONObject = JSONObject().put("ok", true).put("data", data)

    private fun fail(code: String): JSONObject = JSONObject().put("ok", false).put("error", code)
}
