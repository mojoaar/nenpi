package dev.mojoaar.nenpi.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.domain.DeepSeekRateSchedule
import dev.mojoaar.nenpi.domain.DeepSeekTier
import dev.mojoaar.nenpi.domain.ProviderDetails
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import java.math.BigDecimal
import java.time.Instant

internal fun providerDashboardLinks(provider: ProviderId): List<Pair<String, String>> = when (provider) {
    ProviderId.COMMAND_CODE -> listOf(
        "menu.commandCodeUsage" to "https://commandcode.ai/usage",
        "menu.commandCodeBilling" to "https://commandcode.ai/billing"
    )
    ProviderId.OPEN_CODE_GO -> listOf(
        "menu.openCodeConsole" to "https://opencode.ai/console/workspace"
    )
    ProviderId.DEEP_SEEK -> listOf(
        "menu.deepSeekPlatform" to "https://platform.deepseek.com/usage"
    )
}

@Composable
internal fun ProviderDetailsContent(
    provider: ProviderId,
    details: ProviderDetails?,
    settings: AppSettings,
    loc: Localization,
    now: Instant
) {
    if (details == null) return
    val colors = LocalNenpi.current
    val showDollars = provider != ProviderId.COMMAND_CODE || settings.showCommandCodeDollars
    val lines = mutableListOf<String>()
    if (provider == ProviderId.DEEP_SEEK) {
        val tier = DeepSeekRateSchedule.tier(now)
        val next = DeepSeekRateSchedule.nextTransition(now)
        val countdown = durationText(next.epochSecond - now.epochSecond, loc)
        lines += if (tier == DeepSeekTier.PEAK) {
            loc.t("deepSeek.peakCountdown", countdown)
        } else {
            loc.t("deepSeek.offPeakCountdown", countdown)
        }
    }
    if (details.balanceUnavailable) {
        lines += loc.t("details.balanceUnavailable")
    }
    if (provider == ProviderId.DEEP_SEEK) {
        details.balanceBreakdowns.forEach { breakdown ->
            val pieces = mutableListOf<String>()
            if (breakdown.toppedUp.amount > BigDecimal.ZERO) pieces += loc.t("details.toppedUp", formatMoney(breakdown.toppedUp))
            if (breakdown.granted.amount > BigDecimal.ZERO) pieces += loc.t("details.granted", formatMoney(breakdown.granted))
            if (pieces.isNotEmpty()) lines += pieces.joinToString(" · ")
        }
    }
    if (settings.showExtraCredits) {
        val extra = details.extraCredits
        if (extra != null) {
            lines += loc.t("details.extraCredits", formatMoney(extra))
        }
        if (details.belowThreshold) lines += loc.t("details.lowCredits")
    }
    details.moat?.let { moat ->
        val pieces = mutableListOf("MOAT")
        val savings = moat.savings
        if (savings != null && showDollars && savings.amount > BigDecimal.ZERO) {
            pieces += loc.t("details.moatSaved", formatMoney(savings))
        }
        moat.currentPeriodEnd?.let { end ->
            pieces += loc.t(if (moat.cancelAtPeriodEnd) "details.moatEnds" else "details.moatRenews", formatDate(end))
        }
        lines += pieces.joinToString(" · ")
    }
    if (lines.isNotEmpty()) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            lines.forEach { line ->
                Text(line, fontSize = 11.sp, color = if (line == loc.t("details.balanceUnavailable")) colors.red else colors.muted)
            }
        }
    }
    if (details.spendLimits.isNotEmpty()) {
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            details.spendLimits.forEach { limit ->
                val title = when (limit.scope) {
                    "model" -> limit.modelLabel ?: loc.t("details.model")
                    "budget" -> loc.t("details.budget")
                    else -> loc.t("details.orgWide")
                }
                val value = spendLimitValueText(limit, loc, showDollars)
                val suffix = limit.resetInterval?.let { interval ->
                    if (interval in listOf("daily", "weekly", "monthly")) " " + loc.t("period.$interval") else ""
                } ?: ""
                val extra = if (limit.isLimited) " · " + loc.t("window.limitReached") else ""
                Text(
                    "$title  $value$suffix$extra",
                    fontSize = 11.sp,
                    color = if (limit.isLimited) colors.red else colors.muted,
                    fontFamily = FontFamily.Monospace
                )
            }
        }
    }
}
