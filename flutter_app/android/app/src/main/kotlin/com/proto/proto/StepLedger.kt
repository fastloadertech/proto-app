package com.proto.proto

import android.content.Context
import android.provider.Settings
import android.os.SystemClock
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZoneId

/** Durable native authority for TYPE_STEP_COUNTER samples. Never uses network data. */
internal class StepLedger(context: Context) {
    private val app = context.applicationContext
    private val preferences = app.getSharedPreferences("proto_sensor_steps_v1", Context.MODE_PRIVATE)

    companion object {
        private val lock = Any()
        const val ACTION_CHANGED = "com.proto.proto.STEPS_CHANGED"
    }

    fun enabled(): Boolean = preferences.getBoolean("enabled", false)

    fun setEnabled(value: Boolean) = synchronized(lock) {
        preferences.edit().putBoolean("enabled", value)
            .apply {
                if (value && !preferences.contains("startDate")) {
                    putString("startDate", LocalDate.now().toString())
                }
            }.commit()
    }

    fun setError(message: String?) = synchronized(lock) {
        preferences.edit().putString("error", message).commit()
    }

    /** An event timestamp identifies its last step, even when delivery is delayed. */
    fun record(rawCount: Float, sensorTimestampNanos: Long): Boolean = synchronized(lock) {
        if (!enabled() || !rawCount.isFinite() || rawCount < 0f || sensorTimestampNanos <= 0L) {
            return@synchronized false
        }
        val count = rawCount.toLong()
        val boot = Settings.Global.getInt(app.contentResolver, Settings.Global.BOOT_COUNT, -1)
        val lastCount = preferences.getLong("lastCount", -1L)
        val lastTimestamp = preferences.getLong("lastSensorTimestampNanos", -1L)
        val lastBoot = preferences.getInt("lastBootCount", -1)
        val bootEpoch = System.currentTimeMillis() - SystemClock.elapsedRealtime()
        val lastBootEpoch = preferences.getLong("lastBootEpochMillis", -1L)
        val bootChanged = lastCount >= 0 && if (boot >= 0 && lastBoot >= 0) {
            boot != lastBoot
        } else {
            lastBootEpoch >= 0 && kotlin.math.abs(bootEpoch - lastBootEpoch) > 300_000L
        }
        val transition = StepCounterMath.transition(
            lastCount.takeIf { it >= 0 }, lastTimestamp.takeIf { it >= 0 },
            bootChanged, count, sensorTimestampNanos
        ) ?: return@synchronized false
        val rebooted = transition.reset
        val eventTimeMillis = StepCounterMath.eventWallMillis(
            System.currentTimeMillis(), SystemClock.elapsedRealtimeNanos(), sensorTimestampNanos)
        val day = StepCounterMath.localDay(eventTimeMillis, ZoneId.systemDefault())
        val days = JSONObject(preferences.getString("days", "{}") ?: "{}")
        val dayData = days.optJSONObject(day) ?: JSONObject()
        val existing = dayData.optLong("steps", 0L)
        val delta = transition.delta
        val updated = StepCounterMath.addToDay(existing, delta) ?: return@synchronized false
        if (!dayData.has("baseline")) dayData.put("baseline", if (rebooted) 0L else count - delta)
        dayData.put("steps", updated)
        dayData.put("lastCounter", count)
        dayData.put("lastEventNanos", sensorTimestampNanos)
        days.put(day, dayData)
        val resetCount = preferences.getInt("resetCount", 0) + if (rebooted) 1 else 0
        preferences.edit()
            .putString("days", days.toString())
            .putLong("lastCount", count)
            .putLong("lastSensorTimestampNanos", sensorTimestampNanos)
            .putInt("lastBootCount", boot)
            .putLong("lastBootEpochMillis", bootEpoch)
            .putInt("resetCount", resetCount)
            .putString("lastDate", day)
            .putLong("lastEventWallMillis", eventTimeMillis)
            .putString("error", null)
            .commit()
    }

    fun snapshot(): Map<String, Any?> = synchronized(lock) {
        val days = JSONObject(preferences.getString("days", "{}") ?: "{}")
        val values = mutableMapOf<String, Long>()
        val keys = days.keys()
        while (keys.hasNext()) {
            val day = keys.next()
            val entry = days.optJSONObject(day)
            if (entry != null && entry.has("steps")) values[day] = entry.optLong("steps")
        }
        mapOf(
            "enabled" to enabled(),
            "startDate" to preferences.getString("startDate", null),
            "days" to values,
            "lastCount" to if (preferences.contains("lastCount")) preferences.getLong("lastCount", -1) else null,
            "lastSensorTimestampNanos" to if (preferences.contains("lastSensorTimestampNanos")) preferences.getLong("lastSensorTimestampNanos", -1) else null,
            "resetCount" to preferences.getInt("resetCount", 0),
            "lastDate" to preferences.getString("lastDate", null),
            "error" to preferences.getString("error", null),
            "tracking" to StepCounterService.running,
        )
    }
}
