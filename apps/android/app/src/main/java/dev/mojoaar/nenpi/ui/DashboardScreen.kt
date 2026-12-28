package dev.mojoaar.nenpi.ui

import androidx.compose.foundation.BorderStroke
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
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.domain.CardState
import dev.mojoaar.nenpi.domain.DisplayStyle
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.UsageForecast
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageSummary
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import java.time.Instant

private val AUTH_ERROR_KEYS = setOf("error.unauthorized", "error.forbidden", "error.keychainDenied")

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
                        snapshot.accountName ?: "",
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
                        val errKey = card?.errorKey ?: "error.unknown"
                        Text(loc.t(errKey), color = colors.red, fontSize = 13.sp)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            TextButton(onClick = onRefresh) { Text(loc.t("action.refresh")) }
                            if (errKey in AUTH_ERROR_KEYS) {
                                TextButton(onClick = onOpenProviders) { Text(loc.t("action.openSettings")) }
                            }
                        }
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
                        val errKey = card.errorKey ?: "error.unknown"
                        Text(loc.t(errKey), color = colors.red, fontSize = 12.sp)
                        if (errKey in AUTH_ERROR_KEYS) {
                            TextButton(onClick = onOpenProviders) { Text(loc.t("action.openSettings")) }
                        }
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
                RingGaugeOrCoin(focus, showDollars)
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
