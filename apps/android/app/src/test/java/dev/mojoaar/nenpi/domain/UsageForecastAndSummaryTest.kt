package dev.mojoaar.nenpi.domain

import dev.mojoaar.nenpi.data.CredentialsResolver
import dev.mojoaar.nenpi.data.SecretAccounts
import dev.mojoaar.nenpi.data.SecretStore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Instant

private class FakeSecretStore : SecretStore {
    private val map = mutableMapOf<String, String>()
    override fun get(account: String): String? = map[account]
    override fun save(account: String, value: String) { map[account] = value }
    override fun delete(account: String) { map.remove(account) }
}

class UsageForecastAndSummaryTest {
    private val now = Instant.parse("2026-12-26T12:00:00Z")

    @Test fun forecastProjectsLimitBeforeReset() {
        val resetAt = now.plusSeconds(3600)
        val previous = ProviderSnapshot(
            provider = ProviderId.COMMAND_CODE,
            updatedAt = now.minusSeconds(600),
            windows = listOf(UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(60.0), resetAt = resetAt))
        )
        val current = ProviderSnapshot(
            provider = ProviderId.COMMAND_CODE,
            updatedAt = now,
            windows = listOf(UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(80.0), resetAt = resetAt))
        )
        val forecast = UsageForecastCalculator.forecasts(current, previous)[WindowId.FIVE_HOUR]
        assertNotNull(forecast)
        assertEquals(600L, forecast!!.secondsToLimit)
    }

    @Test fun forecastIsNullWhenPaceStaysBelowLimitOrAlreadyReached() {
        val resetAt = now.plusSeconds(3600)
        val previous = ProviderSnapshot(
            provider = ProviderId.COMMAND_CODE,
            updatedAt = now.minusSeconds(600),
            windows = listOf(UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(10.0), resetAt = resetAt))
        )
        val slow = ProviderSnapshot(
            provider = ProviderId.COMMAND_CODE,
            updatedAt = now,
            windows = listOf(UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(11.0), resetAt = resetAt))
        )
        assertNull(UsageForecastCalculator.forecasts(slow, previous)[WindowId.FIVE_HOUR])

        val reached = ProviderSnapshot(
            provider = ProviderId.COMMAND_CODE,
            updatedAt = now,
            windows = listOf(UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(100.0), resetAt = resetAt, isLimited = true))
        )
        assertNull(UsageForecastCalculator.forecasts(reached, previous)[WindowId.FIVE_HOUR])
    }

    @Test fun summaryCountsLimitsAndProviderIssues() {
        val okCard = ProviderCardState(
            provider = ProviderId.DEEP_SEEK,
            state = CardState.OK,
            snapshot = ProviderSnapshot(ProviderId.DEEP_SEEK, updatedAt = now, windows = emptyList())
        )
        val limitCard = ProviderCardState(
            provider = ProviderId.COMMAND_CODE,
            state = CardState.OK,
            snapshot = ProviderSnapshot(
                ProviderId.COMMAND_CODE,
                updatedAt = now,
                windows = listOf(UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(100.0), isLimited = true))
            )
        )
        val errCard = ProviderCardState(
            provider = ProviderId.OPEN_CODE_GO,
            state = CardState.ERROR,
            errorKey = "error.network"
        )

        assertEquals("status.allClear", UsageSummary.from(listOf(okCard)).statusKey)
        assertEquals("status.limitReached", UsageSummary.from(listOf(limitCard)).statusKey)
        assertEquals("status.providerIssue", UsageSummary.from(listOf(errCard)).statusKey)
        assertEquals("status.both", UsageSummary.from(listOf(limitCard, errCard)).statusKey)
    }

    @Test fun credentialsResolverTrimsAndIncludesOrgIdOnlyForOpenCode() {
        val secrets = FakeSecretStore().apply {
            save(SecretAccounts.COMMAND_CODE, "  cc-key  ")
            save(SecretAccounts.OPEN_CODE_GO, " oc-key ")
            save(SecretAccounts.OPEN_CODE_ORG_ID, " org-123 ")
        }
        val resolver = CredentialsResolver(secrets)

        val cc = resolver.credentials(ProviderId.COMMAND_CODE)
        assertEquals("cc-key", cc?.apiKey)
        assertNull(cc?.orgID)

        val oc = resolver.credentials(ProviderId.OPEN_CODE_GO)
        assertEquals("oc-key", oc?.apiKey)
        assertEquals("org-123", oc?.orgID)
    }

    @Test fun normalizedAtResetsExpiredWindowsAndClearsLimit() {
        val expiredReset = now.minusSeconds(60)
        val futureReset = now.plusSeconds(600)
        val snapshot = ProviderSnapshot(
            provider = ProviderId.COMMAND_CODE,
            updatedAt = now.minusSeconds(1200),
            windows = listOf(
                UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(100.0), resetAt = expiredReset, isLimited = true),
                UsageWindow(WindowId.WEEKLY, WindowValue.MoneyAmount(java.math.BigDecimal("15"), java.math.BigDecimal("20")), resetAt = expiredReset, isLimited = true),
                UsageWindow(WindowId.MONTHLY, WindowValue.Percent(42.0), resetAt = futureReset, isLimited = false)
            )
        )

        val normalized = snapshot.normalizedAt(now)
        val fiveHour = normalized.windows[0]
        assertEquals(UsageLevel.NORMAL, fiveHour.level)
        assertEquals(0.0, (fiveHour.value as WindowValue.Percent).points, 0.001)
        assertNull(fiveHour.resetAt)

        val weekly = normalized.windows[1]
        assertEquals(UsageLevel.NORMAL, weekly.level)
        assertEquals(java.math.BigDecimal.ZERO, (weekly.value as WindowValue.MoneyAmount).used)
        assertNull(weekly.resetAt)

        val monthly = normalized.windows[2]
        assertEquals(42.0, (monthly.value as WindowValue.Percent).points, 0.001)
        assertEquals(futureReset, monthly.resetAt)
    }
}
