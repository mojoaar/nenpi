package dev.mojoaar.nenpi.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.domain.CardState
import dev.mojoaar.nenpi.domain.DeepSeekRateSchedule
import dev.mojoaar.nenpi.domain.DeepSeekTier
import dev.mojoaar.nenpi.domain.DisplayStyle
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderDetails
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.UsageForecast
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageSummary
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import java.math.BigDecimal
import java.time.Instant

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DashboardScreen(
    cards: Map<ProviderId, ProviderCardState>,
    settings: AppSettings,
    loc: Localization,
    refreshing: Boolean,
    updatedAt: Instant?,
    now: Instant,
    refreshError: String?,
    onRefresh: () -> Unit,
    onOpenProviders: () -> Unit
) {
    val colors = LocalNenpi.current
    val providers = ProviderId.ordered.filter { it in settings.enabledProviders }
    val orderedCards = providers.mapNotNull { cards[it] }
    val summary = UsageSummary.from(orderedCards)

    PullToRefreshBox(
        isRefreshing = refreshing,
        onRefresh = onRefresh,
        modifier = Modifier.fillMaxSize()
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp, vertical = 18.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BrandMark(38.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        "Nenpi",
                        fontSize = 28.sp,
                        fontWeight = FontWeight.Bold,
                        color = colors.text,
                        letterSpacing = (-0.5).sp
                    )
                    Text(
                        if (updatedAt != null) loc.t("header.updated", formatTime(updatedAt)) else loc.t("header.notUpdated"),
                        fontSize = 12.sp,
                        color = colors.muted
                    )
                }
                OutlinedButton(onClick = onRefresh, enabled = !refreshing) {
                    Text(if (refreshing) loc.t("action.refresh") + "…" else loc.t("action.refresh"))
                }
            }
            if (refreshError != null) {
                Text(refreshError, color = colors.red, fontSize = 13.sp)
            }
            if (providers.isEmpty()) {
                Text(loc.t("widget.noProviders"), color = colors.muted)
            }
            providers.forEach { provider ->
                ProviderCard(
                    provider = provider,
                    card = cards[provider],
                    settings = settings,
                    loc = loc,
                    now = now,
                    onOpenProviders = onOpenProviders,
                    onRefresh = onRefresh
                )
            }
            if (orderedCards.isNotEmpty()) {
                val summaryColor = when {
                    summary.limitsReached > 0 -> colors.red
                    summary.providersNotRefreshing > 0 -> colors.orange
                    else -> colors.muted
                }
                Text(
                    text = loc.t(summary.statusKey, *summary.statusArgs),
                    fontSize = 12.sp,
                    color = summaryColor
                )
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@Composable
private fun ProviderCard(
    provider: ProviderId,
    card: ProviderCardState?,
    settings: AppSettings,
    loc: Localization,
    now: Instant,
    onOpenProviders: () -> Unit,
    onRefresh: () -> Unit
) {
    val colors = LocalNenpi.current
    val uriHandler = LocalUriHandler.current
    val snapshot = card?.snapshot
    val state = card?.state ?: if (snapshot != null) CardState.OK else CardState.MISSING_KEY
    val showDollars = provider != ProviderId.COMMAND_CODE || settings.showCommandCodeDollars
    val planName = snapshot?.let { providerPlanName(it, settings) }

    Surface(
        shape = RoundedCornerShape(24.dp),
        color = colors.surface.copy(alpha = 0.9f),
        border = BorderStroke(1.dp, colors.outline),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            val focusLevel = snapshot?.focusWindow?.level ?: UsageLevel.NORMAL
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(9.dp)
                        .clip(CircleShape)
                        .background(levelColor(focusLevel))
                        .semantics { contentDescription = focusLevel.name.lowercase() }
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    loc.t(provider.labelKey),
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.text
                )
                if (!planName.isNullOrBlank()) {
                    PlanPill(planName)
                }
                if (snapshot?.details?.moat != null) {
                    PlanPill("MOAT", isMoat = true)
                }
                Spacer(Modifier.weight(1f))
                if (!snapshot?.accountName.isNullOrBlank()) {
                    Text(
                        snapshot?.accountName ?: "",
                        fontSize = 11.sp,
                        color = colors.muted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
            if (snapshot == null) {
                when (state) {
                    CardState.MISSING_KEY -> {
                        Text(loc.t("state.missingKey"), color = colors.muted, fontSize = 13.sp)
                        TextButton(onClick = onOpenProviders) { Text(loc.t("action.openSettings")) }
                    }
                    CardState.ERROR -> {
                        Text(loc.t(card?.errorKey ?: "error.unknown"), color = colors.red, fontSize = 13.sp)
                        TextButton(onClick = onRefresh) { Text(loc.t("action.refresh")) }
                    }
                    else -> {
                        Text(loc.t("state.missingKey"), color = colors.muted, fontSize = 13.sp)
                    }
                }
            } else {
                SnapshotBody(
                    provider = provider,
                    snapshot = snapshot,
                    forecasts = card.forecasts,
                    settings = settings,
                    loc = loc,
                    now = now
                )
                when (state) {
                    CardState.MISSING_KEY -> {
                        Text(loc.t("state.missingKey"), color = colors.orange, fontSize = 12.sp)
                        TextButton(onClick = onOpenProviders) { Text(loc.t("action.openSettings")) }
                    }
                    CardState.STALE -> {
                        val time = formatTime(card.staleAt ?: snapshot.updatedAt)
                        Text(loc.t("state.stale", time), color = colors.orange, fontSize = 12.sp)
                    }
                    CardState.ERROR -> {
                        Text(loc.t(card?.errorKey ?: "error.unknown"), color = colors.red, fontSize = 12.sp)
                    }
                    CardState.OK -> Unit
                }
                ProviderDetailsContent(
                    provider = provider,
                    details = snapshot.details,
                    settings = settings,
                    loc = loc,
                    now = now
                )
                val links = providerDashboardLinks(provider)
                if (links.isNotEmpty()) {
                    Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        links.forEach { (labelKey, url) ->
                            Text(
                                text = loc.t(labelKey),
                                fontSize = 11.sp,
                                color = colors.blue,
                                modifier = Modifier.clickable { uriHandler.openUri(url) }
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun providerDashboardLinks(provider: ProviderId): List<Pair<String, String>> = when (provider) {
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
private fun SnapshotBody(
    provider: ProviderId,
    snapshot: ProviderSnapshot,
    forecasts: Map<WindowId, UsageForecast>,
    settings: AppSettings,
    loc: Localization,
    now: Instant
) {
    val colors = LocalNenpi.current
    val showDollars = provider != ProviderId.COMMAND_CODE || settings.showCommandCodeDollars
    val windows = snapshot.windows
    if (windows.isEmpty()) return
    when (settings.displayStyle) {
        DisplayStyle.CARDS -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            windows.forEach { window ->
                WindowRow(window, loc, now, showDollars, settings.showCountdownForecast, forecasts[window.id])
            }
        }
        DisplayStyle.FOCUS -> {
            val focus = snapshot.focusWindow ?: windows.first()
            val others = windows.filter { it.id != focus.id }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                WindowRing(
                    window = focus,
                    loc = loc,
                    now = now,
                    showDollars = showDollars,
                    showCountdown = settings.showCountdownForecast,
                    forecast = forecasts[focus.id]
                )
                Column(Modifier.weight(1f)) {
                    Text(
                        loc.t(focus.id.labelKey).uppercase(),
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = colors.muted,
                        letterSpacing = 0.8.sp
                    )
                    Text(
                        windowValueText(focus, loc, showDollars),
                        fontSize = if (focus.isBalanceOnly || focus.value is WindowValue.Percent) 22.sp else 18.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (focus.level == UsageLevel.REACHED) colors.red else if (focus.level == UsageLevel.WARNING) colors.orange else colors.text,
                        fontFamily = FontFamily.Monospace,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        footerText(focus, loc, now, showDollars, settings.showCountdownForecast, forecasts[focus.id]),
                        fontSize = 11.sp,
                        color = colors.muted
                    )
                }
            }
            if (others.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    others.forEach { window ->
                        WindowRow(window, loc, now, showDollars, settings.showCountdownForecast, forecasts[window.id])
                    }
                }
            }
        }
        DisplayStyle.RINGS -> Row(
            Modifier.horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            windows.forEach { window ->
                WindowRing(
                    window = window,
                    loc = loc,
                    now = now,
                    showDollars = showDollars,
                    showCountdown = settings.showCountdownForecast,
                    forecast = forecasts[window.id]
                )
            }
        }
        DisplayStyle.DENSE -> Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            windows.forEach { window ->
                DenseWindowRow(window, loc, now, showDollars, settings.showCountdownForecast, forecasts[window.id])
            }
        }
    }
}

@Composable
private fun WindowRing(
    window: UsageWindow,
    loc: Localization,
    now: Instant,
    showDollars: Boolean,
    showCountdown: Boolean,
    forecast: UsageForecast?
) {
    val colors = LocalNenpi.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        val value = ringValueText(window, showDollars)
        val color = when (window.level) {
            UsageLevel.REACHED -> colors.red
            UsageLevel.WARNING -> colors.orange
            UsageLevel.NORMAL -> colors.green
        }
        if (window.isBalanceOnly) {
            Coin(value)
        } else {
            Ring(fraction = window.barFraction ?: 0.0, color = color, value = value)
        }
        Text(loc.t(window.id.labelKey), fontSize = 11.sp, fontWeight = FontWeight.Medium, color = colors.muted)
        val detail = footerText(window, loc, now, showDollars, showCountdown, forecast)
        if (detail.isNotBlank()) Text(detail, fontSize = 9.sp, color = colors.muted, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun Coin(text: String, size: Dp = 58.dp) {
    val colors = LocalNenpi.current
    Box(
        Modifier
            .size(size)
            .clip(CircleShape)
            .background(colors.blue),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text,
            fontSize = 10.sp,
            fontWeight = FontWeight.SemiBold,
            color = Color.White,
            maxLines = 1
        )
    }
}

@Composable
private fun Ring(fraction: Double, color: Color, value: String, diameter: Dp = 58.dp, line: Dp = 5.dp) {
    val colors = LocalNenpi.current
    Box(modifier = Modifier.size(diameter), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = line.toPx()
            val inset = stroke / 2f
            val arcSize = Size(size.width - stroke, size.height - stroke)
            drawArc(
                color = colors.elevated,
                startAngle = -90f,
                sweepAngle = 360f,
                useCenter = false,
                topLeft = Offset(inset, inset),
                size = arcSize,
                style = Stroke(width = stroke, cap = StrokeCap.Round)
            )
            if (fraction > 0.0) {
                drawArc(
                    color = color,
                    startAngle = -90f,
                    sweepAngle = (360.0 * fraction.coerceIn(0.0, 1.0)).toFloat(),
                    useCenter = false,
                    topLeft = Offset(inset, inset),
                    size = arcSize,
                    style = Stroke(width = stroke, cap = StrokeCap.Round)
                )
            }
        }
        Text(
            value,
            fontSize = (diameter.value * 0.20f).sp,
            fontWeight = FontWeight.Bold,
            color = colors.text,
            fontFamily = FontFamily.Monospace,
            maxLines = 1
        )
    }
}

@Composable
private fun WindowRow(
    window: UsageWindow,
    loc: Localization,
    now: Instant,
    showDollars: Boolean,
    showCountdown: Boolean,
    forecast: UsageForecast?
) {
    val colors = LocalNenpi.current
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(loc.t(window.id.labelKey), fontSize = 12.sp, color = colors.muted, modifier = Modifier.weight(1f))
            Text(
                windowValueText(window, loc, showDollars),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = colors.text,
                fontFamily = FontFamily.Monospace,
                maxLines = 1
            )
        }
        if (!window.isBalanceOnly) {
            val fraction = window.barFraction
            if (fraction != null) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(5.dp)
                        .clip(CircleShape)
                        .background(colors.elevated)
                ) {
                    Box(
                        Modifier
                            .fillMaxWidth(fraction.toFloat().coerceIn(0f, 1f))
                            .height(5.dp)
                            .clip(CircleShape)
                            .background(levelColor(window.level))
                    )
                }
            }
        }
        val footer = footerText(window, loc, now, showDollars, showCountdown, forecast)
        if (footer.isNotBlank()) {
            Text(footer, fontSize = 10.sp, color = footerColor(window.level))
        }
    }
}

@Composable
private fun DenseWindowRow(
    window: UsageWindow,
    loc: Localization,
    now: Instant,
    showDollars: Boolean,
    showCountdown: Boolean,
    forecast: UsageForecast?
) {
    val colors = LocalNenpi.current
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(loc.t(window.id.labelKey), fontSize = 11.sp, color = colors.muted, modifier = Modifier.width(72.dp))
            if (!window.isBalanceOnly) {
                val fraction = window.barFraction
                if (fraction != null) {
                    Box(
                        Modifier
                            .weight(1f)
                            .height(4.dp)
                            .clip(CircleShape)
                            .background(colors.elevated)
                    ) {
                        Box(
                            Modifier
                                .fillMaxWidth(fraction.toFloat().coerceIn(0f, 1f))
                                .height(4.dp)
                                .clip(CircleShape)
                                .background(levelColor(window.level))
                        )
                    }
                    Spacer(Modifier.width(8.dp))
                } else {
                    Spacer(Modifier.weight(1f))
                }
            } else {
                Spacer(Modifier.weight(1f))
            }
            Text(
                windowValueText(window, loc, showDollars),
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                color = colors.text,
                fontFamily = FontFamily.Monospace
            )
        }
        val footer = footerText(window, loc, now, showDollars, showCountdown, forecast)
        if (footer.isNotBlank()) Text(footer, fontSize = 9.sp, color = footerColor(window.level))
    }
}

@Composable
private fun ProviderDetailsContent(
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
                val value = if (showDollars) {
                    loc.t("window.of", formatMoney(limit.spent), formatMoney(limit.limit))
                } else {
                    val cap = limit.limit.amount
                    if (cap > BigDecimal.ZERO) formatPercent((limit.spent.amount / cap * BigDecimal(100)).toDouble()) else "-"
                }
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

@Composable
private fun levelColor(level: UsageLevel): Color {
    val colors = LocalNenpi.current
    return when (level) {
        UsageLevel.REACHED -> colors.red
        UsageLevel.WARNING -> colors.orange
        UsageLevel.NORMAL -> colors.green
    }
}

@Composable
private fun footerColor(level: UsageLevel): Color {
    val colors = LocalNenpi.current
    return when (level) {
        UsageLevel.REACHED -> colors.red
        UsageLevel.WARNING -> colors.orange
        UsageLevel.NORMAL -> colors.muted
    }
}

@Composable
private fun PlanPill(text: String, isMoat: Boolean = false) {
    val colors = LocalNenpi.current
    val tint = if (isMoat) colors.orange else colors.accentStart
    Box(
        Modifier
            .padding(start = 8.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(tint.copy(alpha = 0.18f))
            .padding(horizontal = 7.dp, vertical = 2.dp)
    ) {
        Text(text.uppercase(), fontSize = 9.sp, fontWeight = FontWeight.SemiBold, color = tint, letterSpacing = 0.4.sp)
    }
}
