package com.octop.mobile.core.system

import android.content.Context
import androidx.core.content.edit
import org.json.JSONArray
import org.json.JSONObject
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale

/**
 * 天气缓存。
 *
 * 规则：
 *  1. 打开页面先读缓存，**不发请求**，所以切页面不会卡。
 *  2. 坐标四舍五入到 0.1°（约 11km，等于预报网格的一格）。格子没变、且缓存不超过 5 小时，
 *     就什么都不做——在同一个城市里走动不会触发刷新。
 *  3. 跨格或过期才重新取一次（定位 → 天气 → 地名），后台完成，界面拿到新值再更新。
 */
object WeatherCache {
    private const val PREFS = "octop_weather"
    private const val TTL_MS = 5 * 60 * 60 * 1000L

    fun cached(ctx: Context): WeatherNow? {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!p.getBoolean("has", false)) return null
        val days = ArrayList<ForecastDay>()
        runCatching {
            val arr = JSONArray(p.getString("days", "[]") ?: "[]")
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                days += ForecastDay(
                    label = o.optString("label"),
                    text = o.optString("text"),
                    emoji = o.optString("emoji"),
                    highC = o.optInt("high"),
                    lowC = o.optInt("low")
                )
            }
        }
        return WeatherNow(
            place = p.getString("place", "").orEmpty(),
            tempC = p.getInt("temp", 0),
            feelsC = p.getInt("feels", 0),
            text = p.getString("text", "").orEmpty(),
            emoji = p.getString("emoji", "").orEmpty(),
            highC = p.getInt("high", Int.MIN_VALUE).takeIf { it != Int.MIN_VALUE },
            lowC = p.getInt("low", Int.MIN_VALUE).takeIf { it != Int.MIN_VALUE },
            days = days
        )
    }

    /**
     * 需要时刷新。返回可用数据（可能是旧缓存）；没权限/取不到时返回缓存或 null。
     * 调用方应把结果直接赋给界面，不需要 loading 态。
     */
    suspend fun refreshIfNeeded(ctx: Context, force: Boolean = false): WeatherNow? =
        withContext(Dispatchers.IO) {
            if (!LocalWeather.hasPermission(ctx)) return@withContext null
            val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val prev = cached(ctx)
            val fetchedAt = p.getLong("fetchedAt", 0L)
            val prevCell = p.getString("cell", "").orEmpty()

            val cell = LocalWeather.lastKnownCell(ctx)
            val moved = cell.isNotBlank() && prevCell.isNotBlank() && cell != prevCell
            val stale = prev == null || System.currentTimeMillis() - fetchedAt > TTL_MS

            if (!force && !moved && !stale) return@withContext prev

            val fresh = LocalWeather.load(ctx) ?: return@withContext prev
            save(ctx, fresh, cell.ifBlank { LocalWeather.lastKnownCell(ctx) })
            fresh
        }

    private fun save(ctx: Context, w: WeatherNow, cell: String) {
        val days = JSONArray()
        w.days.forEach { d ->
            days.put(
                JSONObject()
                    .put("label", d.label)
                    .put("text", d.text)
                    .put("emoji", d.emoji)
                    .put("high", d.highC)
                    .put("low", d.lowC)
            )
        }
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit {
            putBoolean("has", true)
            putString("place", w.place)
            putInt("temp", w.tempC)
            putInt("feels", w.feelsC)
            putString("text", w.text)
            putString("emoji", w.emoji)
            putInt("high", w.highC ?: Int.MIN_VALUE)
            putInt("low", w.lowC ?: Int.MIN_VALUE)
            putString("days", days.toString())
            putString("cell", cell)
            putLong("fetchedAt", System.currentTimeMillis())
        }
    }

    /** 当前坐标所在的天气网格（0.1°）；拿不到定位返回空串。 */
    fun currentCell(ctx: Context): String = LocalWeather.lastKnownCell(ctx)

    fun cellOf(lat: Double, lon: Double): String =
        String.format(Locale.US, "%.1f,%.1f", lat, lon)
}
