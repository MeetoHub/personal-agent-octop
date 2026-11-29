package com.octop.mobile.core.system

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import org.json.JSONArray
import org.json.JSONObject
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.coroutines.resume

/**
 * 健康数据：步数、睡眠、心率、体重、运动记录。
 *
 * 统一走 Android 官方的 Health Connect——用户的手表/手环厂商 App 往里同步，
 * 我们只读，不直接连各家私有 SDK。没有手环的用户，步数用手机计步传感器兜底。
 *
 * 读取需要 Health Connect 自己的权限（设置页里一次性授权），不是普通运行时权限。
 */
object HealthConnectSource {

    private const val TAG = "HealthData"

    private val PERMISSIONS: Set<String> = setOf(
        HealthPermission.getReadPermission(StepsRecord::class),
        HealthPermission.getReadPermission(SleepSessionRecord::class),
        HealthPermission.getReadPermission(HeartRateRecord::class),
        HealthPermission.getReadPermission(ExerciseSessionRecord::class),
        HealthPermission.getReadPermission(WeightRecord::class),
    )

    private var lastLogged: Set<String>? = null

    /** 给设置页用：授权界面需要知道的权限集合。 */
    fun allPermissions(): Set<String> = PERMISSIONS

    /** "available" / "update_required" / "unavailable" */
    fun availability(ctx: Context): String = when (HealthConnectClient.getSdkStatus(ctx)) {
        HealthConnectClient.SDK_AVAILABLE -> "available"
        HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "update_required"
        else -> "unavailable"
    }

    suspend fun grantedPermissions(ctx: Context): Set<String> {
        // 两处状态都要看：Health Connect 自己的授权集合，以及系统包管理器里的运行时权限。
        // vivo 等 ROM 上两者偶尔不同步，只看一边会一直显示未授权。
        val fromPlatform = PERMISSIONS.filter {
            ContextCompat.checkSelfPermission(ctx, it) == PackageManager.PERMISSION_GRANTED
        }.toSet()
        val fromHealthConnect = if (availability(ctx) == "available") {
            try {
                HealthConnectClient.getOrCreate(ctx).permissionController.getGrantedPermissions()
            } catch (e: Exception) {
                Log.w(TAG, "getGrantedPermissions failed: ${e.message}", e)
                emptySet()
            }
        } else {
            emptySet()
        }
        val granted = fromPlatform + fromHealthConnect
        if (granted != lastLogged) {
            lastLogged = granted
            Log.i(
                TAG,
                "health granted ${granted.size}/${PERMISSIONS.size} " +
                    "(platform=${fromPlatform.size}, hc=${fromHealthConnect.size}) " +
                    "missing=${PERMISSIONS - granted}",
            )
        }
        return granted
    }

    /**
     * 打开 Health Connect 设置页。
     * 注意：MANAGE_HEALTH_PERMISSIONS 是受保护 action，第三方 App 启动会抛
     * SecurityException（需要 GRANT_RUNTIME_PERMISSIONS），不能直接用。
     */
    fun settingsIntent(ctx: Context): Intent {
        val settings = Intent("androidx.health.ACTION_HEALTH_CONNECT_SETTINGS").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (settings.resolveActivity(ctx.packageManager) != null) return settings
        return Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }

    suspend fun daily(ctx: Context, days: Int, includeToday: Boolean = false): JSONObject {
        val n = days.coerceIn(1, 365)
        val status = availability(ctx)
        val client = if (status == "available") {
            runCatching { HealthConnectClient.getOrCreate(ctx) }.getOrNull()
        } else {
            null
        }
        val granted = client?.let {
            runCatching { it.permissionController.getGrantedPermissions() }.getOrNull()
        } ?: emptySet()
        val missing = PERMISSIONS - granted

        val zone = ZoneId.systemDefault()
        val today = LocalDate.now(zone)
        val newest = if (includeToday) 0 else 1
        val oldest = if (includeToday) n - 1 else n
        val stepHistory = StepCounter.history(ctx)
        val arr = JSONArray()
        for (offset in oldest downTo newest) {
            val date = today.minusDays(offset.toLong())
            arr.put(
                oneDay(
                    ctx = ctx,
                    client = client,
                    granted = granted,
                    zone = zone,
                    date = date,
                    isToday = offset == 0,
                    stepHistory = stepHistory,
                )
            )
        }
        Log.i(TAG, "daily days=$n today=$includeToday status=$status granted=${granted.size} missing=${missing.size}")

        return ok(
            JSONObject()
                .put("days", arr)
                .put("today_included", includeToday)
                .put("health_connect", status)
                .put("missing_permissions", JSONArray().apply { missing.forEach { put(it) } })
        )
    }

    private suspend fun oneDay(
        ctx: Context,
        client: HealthConnectClient?,
        granted: Set<String>,
        zone: ZoneId,
        date: LocalDate,
        isToday: Boolean,
        stepHistory: Map<String, Long>,
    ): JSONObject {
        val start = date.atStartOfDay(zone).toInstant()
        val end = if (isToday) Instant.now() else date.plusDays(1).atStartOfDay(zone).toInstant()
        val entry = JSONObject()
            .put("date", date.toString())
            .put("steps", JSONObject.NULL)
            .put("steps_source", JSONObject.NULL)
            .put("sleep_minutes", JSONObject.NULL)
            .put("sleep_sessions", 0)
            .put("heart_rate", JSONObject.NULL)
            .put("weight_kg", JSONObject.NULL)
            .put("workouts", JSONArray())
            .put("partial", isToday)
        if (client == null) {
            // 没有 Health Connect：今天用手机计步器，过去几天用之前存下的估算
            fillSensorSteps(ctx, entry, date, isToday, stepHistory)
            return entry
        }

        val range = TimeRangeFilter.between(start, end)

        if (HealthPermission.getReadPermission(StepsRecord::class) in granted) {
            runCatching { client.aggregate(AggregateRequest(setOf(StepsRecord.COUNT_TOTAL), range)) }
                .getOrNull()
                ?.let { response ->
                    // 0 表示 Health Connect 里没有记录（没有 App 写入），不是真的走了一步
                    val hcSteps = response[StepsRecord.COUNT_TOTAL]
                    if (hcSteps != null && hcSteps > 0) {
                        entry.put("steps", hcSteps).put("steps_source", "health_connect")
                    }
                }
        }
        if (entry.isNull("steps")) {
            fillSensorSteps(ctx, entry, date, isToday, stepHistory)
        }

        if (HealthPermission.getReadPermission(SleepSessionRecord::class) in granted) {
            // 睡眠按「醒来日」归属：昨晚 23:30 睡到今早 7:00，算今天。
            // 多往前看 18 小时，才能把跨午夜的那段完整算进来。
            val sleepStart = start.minusSeconds(18 * 3_600L)
            val records = runCatching {
                client.readRecords(
                    ReadRecordsRequest(
                        recordType = SleepSessionRecord::class,
                        timeRangeFilter = TimeRangeFilter.between(sleepStart, end),
                    )
                ).records.filter { !it.endTime.isBefore(start) && !it.endTime.isAfter(end) }
            }.getOrDefault(emptyList())
            val minutes = records.sumOf { Duration.between(it.startTime, it.endTime).toMinutes() }
            entry.put(
                "sleep_minutes",
                if (records.isEmpty()) JSONObject.NULL else minutes,
            ).put("sleep_sessions", records.size)
        }

        if (HealthPermission.getReadPermission(HeartRateRecord::class) in granted) {
            runCatching {
                client.aggregate(
                    AggregateRequest(
                        metrics = setOf(
                            HeartRateRecord.BPM_AVG,
                            HeartRateRecord.BPM_MIN,
                            HeartRateRecord.BPM_MAX,
                        ),
                        timeRangeFilter = range,
                    )
                )
            }.getOrNull()?.let { response ->
                val avg = response[HeartRateRecord.BPM_AVG]
                if (avg != null) {
                    entry.put(
                        "heart_rate",
                        JSONObject()
                            .put("avg", avg)
                            .put("min", response[HeartRateRecord.BPM_MIN])
                            .put("max", response[HeartRateRecord.BPM_MAX]),
                    )
                }
            }
        }

        if (HealthPermission.getReadPermission(WeightRecord::class) in granted) {
            runCatching {
                client.aggregate(
                    AggregateRequest(setOf(WeightRecord.WEIGHT_AVG), range)
                )
            }.getOrNull()?.get(WeightRecord.WEIGHT_AVG)?.let {
                entry.put("weight_kg", it.inKilograms)
            }
        }

        if (HealthPermission.getReadPermission(ExerciseSessionRecord::class) in granted) {
            val workouts = JSONArray()
            runCatching {
                client.readRecords(
                    ReadRecordsRequest(
                        recordType = ExerciseSessionRecord::class,
                        timeRangeFilter = range,
                    )
                ).records
            }.getOrDefault(emptyList()).forEach { record ->
                val from = maxOf(record.startTime, start)
                val to = minOf(record.endTime, end)
                if (to <= from) return@forEach
                workouts.put(
                    JSONObject()
                        .put("type", workoutType(record.exerciseType))
                        .put("title", record.title ?: "")
                        .put("minutes", Duration.between(from, to).toMinutes())
                )
            }
            entry.put("workouts", workouts)
        }

        return entry
    }

    /**
     * 诊断：最近 N 天 Health Connect 里的步数记录，按「来源 App + 设备」分组。
     * 用来回答「为什么只有几天步数」——是 HC 里本来就没有，还是某个 App 没写。
     */
    suspend fun stepSources(ctx: Context, days: Int = 90): JSONObject {
        val status = availability(ctx)
        if (status != "available") return fail("health_connect_$status")
        val client = runCatching { HealthConnectClient.getOrCreate(ctx) }.getOrNull()
            ?: return fail("health_connect_unavailable")
        val granted = runCatching {
            client.permissionController.getGrantedPermissions()
        }.getOrDefault(emptySet())
        val stepsPermission = HealthPermission.getReadPermission(StepsRecord::class)
        if (stepsPermission !in granted) return fail("permission_denied")
        val zone = ZoneId.systemDefault()
        val end = Instant.now()
        val start = LocalDate.now(zone)
            .minusDays((days.coerceIn(1, 365) - 1).toLong())
            .atStartOfDay(zone)
            .toInstant()
        val records = runCatching {
            client.readRecords(
                ReadRecordsRequest(
                    recordType = StepsRecord::class,
                    timeRangeFilter = TimeRangeFilter.between(start, end),
                    pageSize = 5000,
                )
            ).records
        }.getOrDefault(emptyList())
        val grouped = LinkedHashMap<String, MutableMap<String, Any>>()
        for (record in records) {
            val pkg = record.metadata.dataOrigin.packageName
            val model = record.metadata.device?.model ?: ""
            val key = "$pkg|$model"
            val date = record.startTime.atZone(zone).toLocalDate().toString()
            val entry = grouped.getOrPut(key) {
                mutableMapOf(
                    "package" to pkg,
                    "model" to model,
                    "count" to 0,
                    "steps" to 0L,
                    "first" to date,
                    "last" to date,
                )
            }
            entry["count"] = (entry["count"] as Int) + 1
            entry["steps"] = (entry["steps"] as Long) + record.count
            if (date < entry["first"] as String) entry["first"] = date
            if (date > entry["last"] as String) entry["last"] = date
        }
        val arr = JSONArray()
        grouped.values.forEach { arr.put(JSONObject(it)) }
        return ok(JSONObject().put("days", days).put("sources", arr))
    }

    /**
     * 没有 Health Connect 步数时的兜底：
     * 今天用手机计步器的当日累计，过去几天用之前存下来的估算。
     */
    private suspend fun fillSensorSteps(
        ctx: Context,
        entry: JSONObject,
        date: LocalDate,
        isToday: Boolean,
        stepHistory: Map<String, Long>,
    ) {
        if (isToday) {
            StepCounter.readToday(ctx)?.let {
                entry.put("steps", it.steps)
                    .put("steps_source", it.source)
                    .put("sensor_window_start", it.since)
            }
        } else {
            stepHistory[date.toString()]?.let {
                entry.put("steps", it).put("steps_source", "sensor_history")
            }
        }
    }

    private fun workoutType(type: Int): String = when (type) {
        ExerciseSessionRecord.EXERCISE_TYPE_WALKING -> "walking"
        ExerciseSessionRecord.EXERCISE_TYPE_RUNNING -> "running"
        ExerciseSessionRecord.EXERCISE_TYPE_RUNNING_TREADMILL -> "treadmill"
        ExerciseSessionRecord.EXERCISE_TYPE_BIKING -> "biking"
        ExerciseSessionRecord.EXERCISE_TYPE_BIKING_STATIONARY -> "biking_indoor"
        ExerciseSessionRecord.EXERCISE_TYPE_SWIMMING_POOL -> "swimming_pool"
        ExerciseSessionRecord.EXERCISE_TYPE_SWIMMING_OPEN_WATER -> "swimming_open_water"
        ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING -> "strength"
        ExerciseSessionRecord.EXERCISE_TYPE_YOGA -> "yoga"
        ExerciseSessionRecord.EXERCISE_TYPE_HIKING -> "hiking"
        ExerciseSessionRecord.EXERCISE_TYPE_DANCING -> "dancing"
        else -> "other"
    }

    private fun ok(data: JSONObject): JSONObject = JSONObject().put("ok", true).put("data", data)

    private fun fail(reason: String): JSONObject =
        JSONObject().put("ok", false).put("error", reason)
}
