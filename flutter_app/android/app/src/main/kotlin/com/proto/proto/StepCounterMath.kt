package com.proto.proto

import java.time.Instant
import java.time.ZoneId

internal data class StepTransition(val delta: Long, val reset: Boolean)

/** Pure counter transition rules shared by the native ledger and JVM tests. */
internal object StepCounterMath {
    fun transition(
        lastCount: Long?, lastTimestampNanos: Long?, bootChanged: Boolean,
        count: Long, timestampNanos: Long
    ): StepTransition? {
        if (count < 0L || timestampNanos <= 0L) return null
        if (!bootChanged && lastTimestampNanos != null && timestampNanos <= lastTimestampNanos) return null
        if (lastCount == null) return StepTransition(0L, false)
        if (bootChanged || count < lastCount) return StepTransition(count, true)
        return StepTransition(count - lastCount, false)
    }

    fun addToDay(existing: Long, delta: Long): Long? =
        if (existing < 0L || delta < 0L || Long.MAX_VALUE - existing < delta) null
        else existing + delta

    /** Use the last step's monotonic time, not a delayed callback's date. */
    fun eventWallMillis(nowWallMillis: Long, nowElapsedNanos: Long, eventNanos: Long): Long =
        nowWallMillis - ((nowElapsedNanos - eventNanos).coerceAtLeast(0L) / 1_000_000L)

    fun localDay(eventWallMillis: Long, zone: ZoneId): String =
        Instant.ofEpochMilli(eventWallMillis).atZone(zone).toLocalDate().toString()
}
