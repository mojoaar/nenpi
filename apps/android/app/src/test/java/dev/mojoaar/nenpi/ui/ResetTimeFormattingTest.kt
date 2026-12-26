package dev.mojoaar.nenpi.ui

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

class ResetTimeFormattingTest {
    private val zone = ZoneOffset.UTC

    @Test fun sameDayResetShowsTimeOnly() {
        val now = Instant.parse("2026-12-26T09:00:00Z")
        val reset = Instant.parse("2026-12-26T13:45:00Z")
        assertEquals("13:45", formatResetTime(reset, now, zone))
    }

    @Test fun differentDayResetShowsDateAndTime() {
        val now = Instant.parse("2026-12-26T09:00:00Z")
        val reset = Instant.parse("2026-12-27T01:00:00Z")
        assertEquals("2026-12-27 01:00", formatResetTime(reset, now, zone))
    }

    @Test fun differentMonthResetShowsDateAndTime() {
        val now = Instant.parse("2026-12-31T23:00:00Z")
        val reset = Instant.parse("2027-01-31T13:15:00Z")
        assertEquals("2027-01-31 13:15", formatResetTime(reset, now, zone))
    }
}
