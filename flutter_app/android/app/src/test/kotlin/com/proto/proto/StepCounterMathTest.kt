package com.proto.proto

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

class StepCounterMathTest {
    @Test fun initialReadingSetsBaselineWithoutClaimingEarlierSteps() {
        assertEquals(StepTransition(0, false),
            StepCounterMath.transition(null, null, false, 8420, 100))
    }

    @Test fun incrementalReadingsAccumulateWithoutDuplicates() {
        assertEquals(StepTransition(20, false),
            StepCounterMath.transition(8420, 100, false, 8440, 200))
        assertNull(StepCounterMath.transition(8440, 200, false, 8440, 200))
        assertNull(StepCounterMath.transition(8440, 200, false, 8430, 150))
        assertEquals(StepTransition(0, false),
            StepCounterMath.transition(8440, 200, false, 8440, 300))
    }

    @Test fun midnightAllocatesTheNextDeltaOnce() {
        val yesterday = StepCounterMath.addToDay(8000, 20)
        val today = StepCounterMath.addToDay(0, 30)
        assertEquals(8020L, yesterday)
        assertEquals(30L, today)
        assertEquals(8050L, yesterday!! + today!!)
    }

    @Test fun rebootRetainsPriorTotalAndStartsFromNewCounter() {
        assertEquals(StepTransition(12, true),
            StepCounterMath.transition(9000, 900_000, true, 12, 30_000))
        assertEquals(9012L, StepCounterMath.addToDay(9000, 12))
        assertEquals(StepTransition(3, true),
            StepCounterMath.transition(9000, 900_000, false, 3, 950_000))
    }

    @Test fun invalidValuesAndOverflowAreRejected() {
        assertNull(StepCounterMath.transition(null, null, false, -1, 100))
        assertNull(StepCounterMath.transition(null, null, false, 10, 0))
        assertNull(StepCounterMath.addToDay(Long.MAX_VALUE, 1))
    }

    @Test fun delayedEventStaysOnItsOwnLocalDay() {
        val delivered = Instant.parse("2026-12-16T00:01:00Z").toEpochMilli()
        val event = StepCounterMath.eventWallMillis(
            delivered, 120_000_000_000L, 0L)
        assertEquals("2026-12-15", StepCounterMath.localDay(event, ZoneId.of("UTC")))
        assertEquals("2026-12-16", StepCounterMath.localDay(event,
            ZoneId.of("Asia/Kolkata")))
    }
}
