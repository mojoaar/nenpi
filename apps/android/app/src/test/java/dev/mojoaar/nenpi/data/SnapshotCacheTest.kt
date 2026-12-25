package dev.mojoaar.nenpi.data

import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.PrepaidBalanceBreakdown
import dev.mojoaar.nenpi.domain.ProviderDetails
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.math.BigDecimal
import java.time.Instant

class SnapshotCacheTest {
    @Test fun roundTripsSnapshotsWithoutKeys() {
        val file = File.createTempFile("nenpi-cache", ".json").apply { delete() }
        try {
            val cache = SnapshotCache(file)
            val snapshot = ProviderSnapshot(
                provider = ProviderId.DEEP_SEEK,
                windows = listOf(UsageWindow(WindowId.BALANCE_USD, WindowValue.Credits(Money(BigDecimal("12.50"), "USD")))),
                updatedAt = Instant.ofEpochMilli(1_800_000_000_000),
                details = ProviderDetails(
                    balanceUnavailable = true,
                    balanceBreakdowns = listOf(PrepaidBalanceBreakdown(
                        Money(BigDecimal("2.50"), "USD"), Money(BigDecimal("10.00"), "USD")
                    ))
                )
            )
            cache.save(mapOf(ProviderId.DEEP_SEEK to snapshot))
            assertEquals(mapOf(ProviderId.DEEP_SEEK to snapshot), cache.load())
        } finally {
            file.delete()
        }
    }

    @Test fun missingOrMalformedFileLoadsEmpty() {
        val file = File.createTempFile("nenpi-cache-bad", ".json").apply { writeText("not json") }
        try {
            assertTrue(SnapshotCache(file).load().isEmpty())
        } finally {
            file.delete()
        }
    }
}
