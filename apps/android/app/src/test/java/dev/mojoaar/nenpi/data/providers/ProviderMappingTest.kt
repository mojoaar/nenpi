package dev.mojoaar.nenpi.data.providers

import dev.mojoaar.nenpi.data.network.ApiClient
import dev.mojoaar.nenpi.data.network.ApiResponse
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.ProviderCredential
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant

private class FakeApiClient(
    private val handler: (String, Map<String, String>) -> ApiResponse
) : ApiClient {
    val calls = mutableListOf<Pair<String, Map<String, String>>>()
    override fun get(url: String, headers: Map<String, String>): ApiResponse {
        calls += url to headers
        return handler(url, headers)
    }
}

class ProviderMappingTest {
    private val now = Instant.ofEpochMilli(1_800_000_000_000)

    @Test fun deepSeekMapsCurrenciesBreakdownsAndAvailability() {
        val client = FakeApiClient { url, _ ->
            assertEquals("https://api.deepseek.com/user/balance", url)
            ApiResponse(200, """
                {"is_available":false,"balance_infos":[
                  {"currency":"CNY","total_balance":"110.00","granted_balance":"10.00","topped_up_balance":"100.00"},
                  {"currency":"USD","total_balance":"12.50","granted_balance":"2.50","topped_up_balance":"10.00"},
                  {"currency":"EUR","total_balance":"9.00"}
                ]}
            """.trimIndent())
        }
        val snapshot = runBlocking { DeepSeekProvider(client).fetch(ProviderCredential("ds-key"), now) }

        assertEquals(ProviderId.DEEP_SEEK, snapshot.provider)
        assertEquals(listOf(WindowId.BALANCE_USD, WindowId.BALANCE_CNY), snapshot.windows.map { it.id })
        val usd = snapshot.windows[0].value as WindowValue.Credits
        assertEquals(0, BigDecimal("12.50").compareTo(usd.money.amount))
        assertEquals("USD", usd.money.currency)
        assertTrue(snapshot.windows.all { it.isBalanceOnly && it.level == UsageLevel.NORMAL && !it.isLimited })
        assertTrue(snapshot.details?.balanceUnavailable == true)
        assertEquals(2, snapshot.details?.balanceBreakdowns?.size)
        assertEquals(0, BigDecimal("2.50").compareTo(snapshot.details!!.balanceBreakdowns[0].granted.amount))
        assertEquals(0, BigDecimal("10.00").compareTo(snapshot.details!!.balanceBreakdowns[0].toppedUp.amount))
        assertEquals("Bearer ds-key", client.calls.single().second["Authorization"])
    }

    @Test fun deepSeekRejectsMissingBalances() {
        val client = FakeApiClient { _, _ -> ApiResponse(200, """{"is_available":true,"balance_infos":[]}""") }
        val error = assertThrows(ProviderException::class.java) {
            runBlocking { DeepSeekProvider(client).fetch(ProviderCredential("key"), now) }
        }
        assertEquals(ProviderErrorKind.DECODE, error.kind)
    }

    @Test fun openCodeMapsUsageAndMarksRateLimited() {
        val client = FakeApiClient { url, headers ->
            if (url.startsWith("https://opencode.ai/inference/go/v1/usage")) {
                assertEquals("Bearer oc-key", headers["Authorization"])
                assertEquals("org-1", headers["x-opencode-org-id"])
                ApiResponse(200, """
                {"usage":{
                  "rolling":{"percent":42,"status":"ok","resetsAt":"2026-12-25T18:40:00Z"},
                  "weekly":{"percent":78,"status":"rate-limited","resetsAt":"2026-12-29T09:00:00Z"},
                  "monthly":{"percent":26,"status":"ok","resetsAt":"2027-01-08T00:00:00Z"}
                }}
                """.trimIndent())
            } else ApiResponse(404, "{}")
        }
        val fixedNow = Instant.parse("2026-12-25T12:00:00Z")
        val snapshot = runBlocking { OpenCodeProvider(client).fetch(ProviderCredential("oc-key", "org-1"), fixedNow) }

        assertEquals(ProviderId.OPEN_CODE_GO, snapshot.provider)
        assertEquals(listOf(WindowId.ROLLING, WindowId.WEEKLY, WindowId.MONTHLY), snapshot.windows.map { it.id })
        assertEquals(42.0, (snapshot.windows[0].value as WindowValue.Percent).points, 0.001)
        assertTrue(snapshot.windows[1].isLimited)
        assertEquals(UsageLevel.REACHED, snapshot.windows[1].level)
        assertEquals(Instant.parse("2026-12-29T09:00:00Z"), snapshot.windows[1].resetAt)
    }

    @Test fun commandCodeMapsCreditsOptionalSummaryWhoamiAndSpendLimits() {
        val client = FakeApiClient { url, headers ->
            assertEquals("Bearer cc-key", headers["Authorization"])
            when {
                url.startsWith("https://api.commandcode.ai/v1/whoami") -> ApiResponse(200, """
                    {"user":{"userName":"mojoaar"},"org":{"id":"org-1"},
                     "orgLimits":[{"scope":"org","limit":100,"spent":40,"exceeded":false,"resetInterval":"monthly"}]}
                """.trimIndent())
                url.startsWith("https://api.commandcode.ai/v1/billing/credits") -> {
                    assertTrue(url.contains("orgId=org-1"))
                    ApiResponse(200, """
                    {"credits":{"monthlyCredits":55,"purchasedCredits":10,"freeCredits":2,"belowThreshold":false,
                      "creditThreshold":5},
                     "moat":{"interval":"monthly","currentPeriodEnd":1800003600000,
                      "cancelAtPeriodEnd":false,"savingsTotalUsd":12,"discounts":[{"percent":20}]},
                     "windowLimits":{
                       "fiveHour":{"used":14.19,"cap":14,"exceeded":true,"resetAt":1800007200000},
                       "weekly":{"used":14.19,"cap":35,"exceeded":false,"resetAt":1800100000000}}}
                    """.trimIndent())
                }
                url.startsWith("https://api.commandcode.ai/v1/usage/summary") -> ApiResponse(200, """{"totalMonthlyCredits":30}""")
                else -> ApiResponse(404, "{}")
            }
        }
        val fixedNow = Instant.ofEpochMilli(1_800_000_000_000)
        val snapshot = runBlocking { CommandCodeProvider(client).fetch(ProviderCredential("cc-key"), fixedNow) }

        assertEquals(ProviderId.COMMAND_CODE, snapshot.provider)
        assertEquals("mojoaar", snapshot.accountName)
        assertEquals(listOf(WindowId.FIVE_HOUR, WindowId.WEEKLY, WindowId.MONTHLY), snapshot.windows.map { it.id })
        assertTrue(snapshot.windows[0].isLimited)
        assertEquals(UsageLevel.REACHED, snapshot.windows[0].level)
        val monthly = snapshot.windows[2].value as WindowValue.MoneyAmount
        assertEquals(30.0, monthly.used.toDouble(), 0.001)
        assertEquals(85.0, monthly.cap!!.toDouble(), 0.001)
        assertEquals(55.0, monthly.remaining!!.toDouble(), 0.001)
        assertEquals(Instant.parse("2027-01-15T09:00:00Z"), snapshot.windows[2].resetAt)
        assertEquals(0, BigDecimal("12").compareTo(snapshot.details!!.extraCredits!!.amount))
        assertEquals(1, snapshot.details!!.spendLimits.size)
        assertFalse(snapshot.details!!.balanceUnavailable)
        val moat = snapshot.details!!.moat
        assertNotNull(moat)
        assertEquals("monthly", moat!!.interval)
        assertEquals(Instant.ofEpochMilli(1800003600000), moat.currentPeriodEnd)
        assertFalse(moat.cancelAtPeriodEnd)
        assertEquals(0, BigDecimal("12").compareTo(moat.savings?.amount))
    }

    @Test fun commandCodeUsesCreditsPlanIdFallback() {
        val client = FakeApiClient { url, _ ->
            when {
                url.startsWith("https://api.commandcode.ai/v1/whoami") -> ApiResponse(200, """{"user":{"userName":"mojoaar"}}""")
                url.startsWith("https://api.commandcode.ai/v1/billing/credits") -> ApiResponse(200, """
                    {"credits":{"planId":"goat","monthlyCredits":100},
                     "windowLimits":{"fiveHour":{"used":5,"cap":14,"exceeded":false,"resetAt":1800007200000}}}
                """.trimIndent())
                else -> ApiResponse(404, "{}")
            }
        }
        val snapshot = runBlocking { CommandCodeProvider(client).fetch(ProviderCredential("cc-key"), now) }
        assertEquals("GOAT", snapshot.planName)
        assertNull(snapshot.details?.moat)
    }

    @Test fun openCodeMapsBudgetsReadSpendLimit() {
        val client = FakeApiClient { url, _ ->
            when {
                url.startsWith("https://opencode.ai/inference/go/v1/usage") -> ApiResponse(200, """
                    {"usage":{"rolling":{"percent":10,"status":"ok","resetsAt":"2026-12-25T18:40:00Z"}}}
                """.trimIndent())
                url.startsWith("https://opencode.ai/console/api/v2/me") -> ApiResponse(200, """
                    {"workspace":{"name":"Acme"},"scopes":["budgets:read"],"credential":{"user":{"id":"usr-1"}}}
                """.trimIndent())
                url.startsWith("https://opencode.ai/console/api/v2/budgets/members") -> ApiResponse(200, """
                    [{"user_id":"usr-1","limit_micro_cents":"5000000000","spent_micro_cents":"1250000000","exceeded":false}]
                """.trimIndent())
                else -> ApiResponse(404, "{}")
            }
        }
        val fixedNow = Instant.parse("2026-12-25T12:00:00Z")
        val snapshot = runBlocking { OpenCodeProvider(client).fetch(ProviderCredential("oc-key"), fixedNow) }
        assertEquals("Acme", snapshot.accountName)
        val limit = snapshot.details!!.spendLimits.single()
        assertEquals("budget", limit.scope)
        assertEquals(0, BigDecimal("50").compareTo(limit.limit.amount))
        assertEquals(0, BigDecimal("12.5").compareTo(limit.spent.amount))
    }
}
