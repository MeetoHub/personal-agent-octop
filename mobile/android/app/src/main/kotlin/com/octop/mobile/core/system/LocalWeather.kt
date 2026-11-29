package com.octop.mobile.core.system

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Looper
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import kotlin.coroutines.resume

/** 未来某一天。label 已经是「明天 / 周二」这种给人看的形式。 */
data class ForecastDay(
    val label: String,
    val text: String,
    val emoji: String,
    val highC: Int,
    val lowC: Int
)

/** 当前所在地的天气 + 未来几天（任务页顶部那张卡）。 */
data class WeatherNow(
    val place: String,
    val tempC: Int,
    val feelsC: Int,
    val text: String,
    val emoji: String,
    val highC: Int?,
    val lowC: Int?,
    val days: List<ForecastDay> = emptyList()
)

/**
 * 定位 + 天气。
 *
 * 定位只用系统 LocationManager（不引 Google Play Services）；
 * 天气走 Open-Meteo，免费、无需 key；地名走 BigDataCloud 反查，失败就显示坐标。
 */
object LocalWeather {

    fun hasPermission(ctx: Context): Boolean =
        ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED ||
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    suspend fun load(ctx: Context): WeatherNow? = withContext(Dispatchers.IO) {
        if (!hasPermission(ctx)) return@withContext null
        val loc = currentLocation(ctx) ?: return@withContext null
        val place = reverseGeocode(loc.latitude, loc.longitude)
            ?: String.format(Locale.US, "%.2f, %.2f", loc.latitude, loc.longitude)
        fetchWeather(loc.latitude, loc.longitude)?.let {
            it.copy(place = place)
        }
    }


    /** 最近一次定位所在的天气网格（0.1°，约 11km）；不发任何网络请求。 */
    fun lastKnownCell(ctx: Context): String {
        if (!hasPermission(ctx)) return ""
        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return ""
        val loc = runCatching {
            listOf(
                LocationManager.GPS_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.PASSIVE_PROVIDER
            ).mapNotNull { p -> runCatching { lm.getLastKnownLocation(p) }.getOrNull() }
                .maxByOrNull { it.time }
        }.getOrNull() ?: return ""
        return String.format(Locale.US, "%.1f,%.1f", loc.latitude, loc.longitude)
    }

    // ── 定位 ─────────────────────────────────────────────

    private suspend fun currentLocation(ctx: Context): Location? {
        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return null
        val last = runCatching {
            listOf(
                LocationManager.GPS_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.PASSIVE_PROVIDER
            ).mapNotNull { p -> runCatching { lm.getLastKnownLocation(p) }.getOrNull() }
                .maxByOrNull { it.time }
        }.getOrNull()
        if (last != null && System.currentTimeMillis() - last.time < 30 * 60_000L) return last

        // 没有近半小时的缓存：等一次实时定位，最多 8 秒
        return withTimeoutOrNull(8_000) {
            suspendCancellableCoroutine { cont ->
                var listener: LocationListener? = null
                fun finish(location: Location?) {
                    listener?.let { runCatching { lm.removeUpdates(it) } }
                    if (cont.isActive) cont.resume(location)
                }
                listener = object : LocationListener {
                    override fun onLocationChanged(location: Location) = finish(location)
                    override fun onProviderEnabled(provider: String) = Unit
                    override fun onProviderDisabled(provider: String) = Unit
                    @Deprecated("Deprecated in Java")
                    override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) = Unit
                }
                runCatching {
                    lm.requestLocationUpdates(
                        LocationManager.NETWORK_PROVIDER, 0L, 0f, listener, Looper.getMainLooper()
                    )
                }.onFailure { finish(null) }
                cont.invokeOnCancellation {
                    listener?.let { runCatching { lm.removeUpdates(it) } }
                }
            }
        } ?: last
    }

    // ── 地名 ─────────────────────────────────────────────

    private fun reverseGeocode(lat: Double, lon: Double): String? {
        val body = httpGet(
            "https://api.bigdatacloud.net/data/reverse-geocode-client" +
                "?latitude=$lat&longitude=$lon&localityLanguage=zh-Hans"
        ) ?: return null
        val o = runCatching { JSONObject(body) }.getOrNull() ?: return null
        val city = o.optString("city").ifBlank { o.optString("locality") }
        val district = o.optString("locality").ifBlank { o.optString("principalSubdivision") }
        return when {
            city.isNotBlank() && district.isNotBlank() && district != city -> "$city · $district"
            city.isNotBlank() -> city
            district.isNotBlank() -> district
            else -> o.optString("principalSubdivision").takeIf { it.isNotBlank() }
        }
    }

    // ── 天气 ─────────────────────────────────────────────

    private fun fetchWeather(lat: Double, lon: Double): WeatherNow? {
        val url = "https://api.open-meteo.com/v1/forecast" +
            "?latitude=$lat&longitude=$lon" +
            "&current=temperature_2m,apparent_temperature,weather_code" +
            "&daily=weather_code,temperature_2m_max,temperature_2m_min" +
            "&forecast_days=7&timezone=auto"
        val body = httpGet(url) ?: return null
        val o = runCatching { JSONObject(body) }.getOrNull() ?: return null
        val cur = o.optJSONObject("current") ?: return null
        val daily = o.optJSONObject("daily")
        val code = cur.optInt("weather_code", -1)
        val (text, emoji) = describe(code)
        val days = buildForecast(daily)
        return WeatherNow(
            place = "",
            tempC = Math.round(cur.optDouble("temperature_2m", 0.0)).toInt(),
            feelsC = Math.round(cur.optDouble("apparent_temperature", 0.0)).toInt(),
            text = text,
            emoji = emoji,
            highC = days.firstOrNull()?.highC,
            lowC = days.firstOrNull()?.lowC,
            days = days
        )
    }

    /** daily 三个数组 → 未来几天；最多取 5 天，标签用「明天 / 后天 / 周X」。 */
private fun buildForecast(daily: JSONObject?): List<ForecastDay> {
    if (daily == null) return emptyList()
    val dates = daily.optJSONArray("time") ?: return emptyList()
    val highs = daily.optJSONArray("temperature_2m_max") ?: return emptyList()
    val lows = daily.optJSONArray("temperature_2m_min") ?: return emptyList()
    val codes = daily.optJSONArray("weather_code")
    val out = ArrayList<ForecastDay>(5)
    for (i in 0 until minOf(dates.length(), highs.length(), lows.length(), 5)) {
        val hi = highs.optDouble(i, Double.NaN)
        val lo = lows.optDouble(i, Double.NaN)
        if (hi.isNaN() || lo.isNaN()) continue
        val code = codes?.optInt(i, -1) ?: -1
        val (text, emoji) = describe(code)
        out += ForecastDay(
            label = dayLabel(dates.optString(i), i),
            text = text,
            emoji = emoji,
            highC = Math.round(hi).toInt(),
            lowC = Math.round(lo).toInt()
        )
    }
    return out
}

/** 第 0 天是今天，1 明天，2 后天，之后用周几。 */
private fun dayLabel(date: String, index: Int): String = when (index) {
    0 -> "今天"
    1 -> "明天"
    2 -> "后天"
    else -> {
        val ymd = runCatching {
            val parts = date.split("-")
            java.util.Calendar.getInstance().apply {
                set(parts[0].toInt(), parts[1].toInt() - 1, parts[2].toInt())
            }
        }.getOrNull()
        val names = arrayOf("周日", "周一", "周二", "周三", "周四", "周五", "周六")
        ymd?.let { names[it.get(java.util.Calendar.DAY_OF_WEEK) - 1] } ?: date
    }
}

/** WMO 天气码 → 中文 + 一个 emoji。 */
    private fun describe(code: Int): Pair<String, String> = when (code) {
        0 -> "晴" to "☀️"
        1 -> "晴间多云" to "🌤️"
        2 -> "多云" to "⛅"
        3 -> "阴" to "☁️"
        45, 48 -> "有雾" to "🌫️"
        51, 53, 55, 56, 57 -> "毛毛雨" to "🌦️"
        61, 63, 65, 66, 67 -> "下雨" to "🌧️"
        71, 73, 75, 77 -> "下雪" to "🌨️"
        80, 81, 82 -> "阵雨" to "🌦️"
        85, 86 -> "阵雪" to "🌨️"
        95, 96, 99 -> "雷阵雨" to "⛈️"
        else -> "天气" to "🌡️"
    }

    private fun httpGet(url: String): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 6_000
                readTimeout = 8_000
                setRequestProperty("Accept", "application/json")
                setRequestProperty("User-Agent", "OctopMobile/1.0")
            }
            if (conn.responseCode !in 200..299) return null
            conn.inputStream.bufferedReader().use { it.readText() }
        } catch (_: Exception) {
            null
        } finally {
            conn?.disconnect()
        }
    }
}
