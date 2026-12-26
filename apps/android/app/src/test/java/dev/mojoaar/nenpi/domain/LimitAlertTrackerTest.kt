package dev.mojoaar.nenpi.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

class LimitAlertTrackerTest {
    private val updatedAt = Instant.parse("2026-12-26T09:00:00Z")
    private val resetAt = Instant.parse("2026-12-26T12:00:00Z")

    private fun snapshot(points: Double, reset: Instant?) = ProviderSnapshot(
        provider = ProviderId.COMMAND_CODE,
        windows = listOf(
            UsageWindow(
                id = WindowId.WEEKLY,
                value = WindowValue.Percent(points),
                resetAt = reset,
                isLimited = false
            )
        ),
        updatedAt = updatedAt
    )

    @Test fun warningThenReachedThenResetsNextCycle() {
        val tracker = LimitAlertTracker()

        val warning = tracker.process(listOf(snapshot(95.0, resetAt)))
        assertEquals(1, warning.size)
        assertEquals(LimitAlertKind.WARNING, warning.single().kind)
        assertEquals(ProviderId.COMMAND_CODE, warning.single().provider)
        assertEquals(WindowId.WEEKLY, warning.single().windowId)
        assertEquals(95.0, warning.single().percent ?: 0.0, 0.001)

        assertTrue(tracker.process(listOf(snapshot(96.0, resetAt))).isEmpty())

        val reached = tracker.process(listOf(snapshot(100.0, resetAt)))
        assertEquals(1, reached.size)
        assertEquals(LimitAlertKind.REACHED, reached.single().kind)
        assertTrue(tracker.process(listOf(snapshot(100.0, resetAt))).isEmpty())

        val nextReset = resetAt.plusSeconds(3600)
        val nextWarning = tracker.process(listOf(snapshot(92.0, nextReset)))
        assertEquals(1, nextWarning.size)
        assertEquals(LimitAlertKind.WARNING, nextWarning.single().kind)
    }

    @Test fun reachedWithoutPriorWarningAlertsOnce() {
        val tracker = LimitAlertTracker()
        val alerts = tracker.process(listOf(snapshot(100.0, resetAt)))
        assertEquals(listOf(LimitAlertKind.REACHED), alerts.map { it.kind })
        assertTrue(tracker.process(listOf(snapshot(100.0, resetAt))).isEmpty())
    }

    @Test fun seedOnlySuppressesCurrentCycleAlerts() {
        val tracker = LimitAlertTracker()
        assertTrue(tracker.process(listOf(snapshot(95.0, resetAt)), seedOnly = true).isEmpty())
        assertTrue(tracker.process(listOf(snapshot(95.0, resetAt))).isEmpty())

        val reached = tracker.process(listOf(snapshot(100.0, resetAt)))
        assertEquals(listOf(LimitAlertKind.REACHED), reached.map { it.kind })
    }

    @Test fun normalWindowDoesNotAlert() {
        val tracker = LimitAlertTracker()
        assertTrue(tracker.process(listOf(snapshot(50.0, resetAt))).isEmpty())
        assertEquals(listOf(LimitAlertKind.WARNING), tracker.process(listOf(snapshot(90.0, resetAt))).map { it.kind })
    }
}
