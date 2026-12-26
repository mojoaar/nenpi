package dev.mojoaar.nenpi.ui

import android.content.Intent
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.mojoaar.nenpi.BuildConfig
import dev.mojoaar.nenpi.applyAppIcon
import dev.mojoaar.nenpi.NenpiApplication
import dev.mojoaar.nenpi.R
import dev.mojoaar.nenpi.data.AppGraph
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.data.SecretAccounts
import dev.mojoaar.nenpi.domain.AppIconVariant
import dev.mojoaar.nenpi.domain.CardState
import dev.mojoaar.nenpi.domain.DisplayStyle
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderCredential
import dev.mojoaar.nenpi.domain.ProviderDetails
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.ThemeColor
import dev.mojoaar.nenpi.domain.ThemeMode
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.DeepSeekRateSchedule
import dev.mojoaar.nenpi.domain.DeepSeekTier
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import dev.mojoaar.nenpi.domain.WidgetBackground
import dev.mojoaar.nenpi.domain.openCodePlanBadgeText
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import dev.mojoaar.nenpi.ui.theme.NenpiTheme
import dev.mojoaar.nenpi.widget.updateGlanceWidgets
import androidx.core.content.ContextCompat
import kotlinx.coroutines.launch
import java.math.BigDecimal
import java.math.RoundingMode
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Currency
import java.util.Locale
import kotlin.math.ceil
import androidx.compose.ui.platform.LocalContext

@Composable
fun NenpiApp(graph: AppGraph, initialSettings: AppSettings) {
    val context = androidx.compose.ui.platform.LocalContext.current.applicationContext
    val settings by graph.settings.settings.collectAsState(initial = initialSettings)
    val loc = remember(settings.language) { Localization.load(context, settings.language) }
    NenpiTheme(settings.themeMode, settings.themeColor) {
        val colors = LocalNenpi.current
        var tab by rememberSaveable { mutableIntStateOf(0) }
        var cards by remember { mutableStateOf(graph.usage.initialCards(settings.enabledProviders)) }
        var refreshing by remember { mutableStateOf(false) }
        var refreshError by remember { mutableStateOf<String?>(null) }
        var updatedAt by remember { mutableStateOf(Instant.now()) }
        var credentialRevision by remember { mutableIntStateOf(0) }
        val scope = rememberCoroutineScope()

        fun refresh() {
            if (refreshing) return
            refreshing = true
            refreshError = null
            scope.launch {
                try {
                    val refreshed = graph.usage.refreshAll()
                    cards = refreshed
                    graph.notifications.processSnapshots(
                        refreshed.values.mapNotNull { it.snapshot },
                        settings,
                        loc
                    )
                    updateGlanceWidgets(context)
                } catch (e: Exception) {
                    refreshError = e.message ?: loc.t("error.unknown")
                }
                updatedAt = Instant.now()
                refreshing = false
            }
        }

        var didInitialRefresh by remember { mutableStateOf(false) }
        LaunchedEffect(settings.enabledProviders, credentialRevision) {
            cards = graph.usage.initialCards(settings.enabledProviders)
            if (didInitialRefresh || settings.refreshOnOpen) refresh()
            didInitialRefresh = true
        }

        var firstResume by remember { mutableStateOf(true) }
        LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
            if (firstResume) {
                firstResume = false
            } else if (settings.refreshOnOpen) {
                refresh()
            }
        }

        LaunchedEffect(settings) {
            updateGlanceWidgets(context)
        }

        LaunchedEffect(settings.autoRefreshMinutes, settings.limitNotificationsEnabled) {
            (context as? NenpiApplication)?.scheduleRefresh(
                settings.autoRefreshMinutes,
                settings.limitNotificationsEnabled
            )
        }

        val navLabels = remember(loc) {
            listOf(loc.t("nav.dashboard"), loc.t("settings.providers"), loc.t("nav.settings"))
        }

        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(listOf(colors.background, colors.surface)))
        ) {
            BoxWithConstraints(Modifier.fillMaxSize().systemBarsPadding()) {
                val wide = maxWidth >= 760.dp
                val content: @Composable () -> Unit = {
                    when (tab) {
                        0 -> DashboardScreen(
                            cards = cards,
                            settings = settings,
                            loc = loc,
                            refreshing = refreshing,
                            updatedAt = updatedAt,
                            refreshError = refreshError,
                            onRefresh = { refresh() },
                            onOpenProviders = { tab = 1 }
                        )
                        1 -> ProvidersScreen(
                            graph = graph,
                            settings = settings,
                            loc = loc,
                            credentialRevision = credentialRevision,
                            onCredentialsChanged = { credentialRevision++ }
                        )
                        else -> SettingsScreen(
                            graph = graph,
                            settings = settings,
                            loc = loc
                        )
                    }
                }
                if (wide) {
                    Row(Modifier.fillMaxSize()) {
                        NavigationRail(containerColor = colors.surface.copy(alpha = 0.72f)) {
                            Spacer(Modifier.height(16.dp))
                            navLabels.forEachIndexed { index, label ->
                                NavigationRailItem(
                                    selected = tab == index,
                                    onClick = { tab = index },
                                    icon = { NavDot(selected = tab == index) },
                                    label = { Text(label, fontSize = 11.sp, maxLines = 1) }
                                )
                            }
                        }
                        Box(Modifier.weight(1f).fillMaxSize()) { content() }
                    }
                } else {
                    Scaffold(
                        containerColor = Color.Transparent,
                        bottomBar = {
                            NavigationBar(containerColor = colors.surface.copy(alpha = 0.96f)) {
                                navLabels.forEachIndexed { index, label ->
                                    NavigationBarItem(
                                        selected = tab == index,
                                        onClick = { tab = index },
                                        icon = { NavDot(selected = tab == index) },
                                        label = { Text(label, fontSize = 11.sp, maxLines = 1) }
                                    )
                                }
                            }
                        }
                    ) { padding ->
                        Box(Modifier.padding(padding).fillMaxSize()) { content() }
                    }
                }
            }
        }
    }
}

@Composable
private fun NavDot(selected: Boolean) {
    val colors = LocalNenpi.current
    Box(
        Modifier
            .size(if (selected) 10.dp else 7.dp)
            .clip(CircleShape)
            .background(if (selected) colors.accentMid else colors.faint)
    )
}

@Composable
private fun BrandMark(size: Dp = 34.dp) {
    val colors = LocalNenpi.current
    Box(
        modifier = Modifier
            .size(size)
            .clip(RoundedCornerShape(size * 0.3f))
            .background(
                Brush.linearGradient(
                    listOf(colors.accentEnd, colors.accentMid, colors.accentStart)
                )
            ),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            painter = painterResource(R.drawable.ic_nenpi_flame),
            contentDescription = null,
            tint = colors.background,
            modifier = Modifier.size(size * 0.62f)
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DashboardScreen(
    cards: Map<ProviderId, ProviderCardState>,
    settings: AppSettings,
    loc: Localization,
    refreshing: Boolean,
    updatedAt: Instant,
    refreshError: String?,
    onRefresh: () -> Unit,
    onOpenProviders: () -> Unit
) {
    val colors = LocalNenpi.current
    val providers = ProviderId.ordered.filter { it in settings.enabledProviders }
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
                    loc.t("header.updated", formatTime(updatedAt)),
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
            val card = cards[provider]
            ProviderCard(
                provider = provider,
                card = card,
                settings = settings,
                loc = loc,
                onOpenProviders = onOpenProviders,
                onRefresh = onRefresh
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
    onOpenProviders: () -> Unit,
    onRefresh: () -> Unit
) {
    val colors = LocalNenpi.current
    val snapshot = card?.snapshot
    val state = card?.state ?: if (snapshot != null) CardState.OK else CardState.MISSING_KEY
    val showDollars = provider != ProviderId.COMMAND_CODE || settings.showCommandCodeDollars
    val planName = if (provider == ProviderId.OPEN_CODE_GO) {
        openCodePlanBadgeText(settings.openCodePlan) ?: snapshot?.planName
    } else {
        snapshot?.planName
    }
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
                    settings = settings,
                    loc = loc
                )
                when (state) {
                    CardState.MISSING_KEY -> {
                        Text(loc.t("state.missingKey"), color = colors.orange, fontSize = 12.sp)
                        TextButton(onClick = onOpenProviders) { Text(loc.t("action.openSettings")) }
                    }
                    CardState.STALE -> {
                        val time = formatTime(card?.staleAt ?: snapshot.updatedAt)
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
                    now = snapshot.updatedAt
                )
            }
        }
    }
}

@Composable
private fun SnapshotBody(
    provider: ProviderId,
    snapshot: ProviderSnapshot,
    settings: AppSettings,
    loc: Localization
) {
    val colors = LocalNenpi.current
    val showDollars = provider != ProviderId.COMMAND_CODE || settings.showCommandCodeDollars
    val windows = snapshot.windows
    if (windows.isEmpty()) return
    val now = snapshot.updatedAt
    when (settings.displayStyle) {
        DisplayStyle.CARDS -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            windows.forEach { window ->
                WindowRow(window, loc, now, showDollars, settings.showCountdownForecast)
            }
        }
        DisplayStyle.FOCUS -> {
            val focus = snapshot.focusWindow ?: windows.first()
            val others = windows.filter { it.id != focus.id }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                WindowRing(window = focus, loc = loc, now = now, showDollars = showDollars)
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
                    Text(footerText(focus, loc, now, showDollars, settings.showCountdownForecast), fontSize = 11.sp, color = colors.muted)
                }
            }
            if (others.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    others.forEach { window ->
                        WindowRow(window, loc, now, showDollars, settings.showCountdownForecast)
                    }
                }
            }
        }
        DisplayStyle.RINGS -> Row(
            Modifier.horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            windows.forEach { window ->
                WindowRing(window = window, loc = loc, now = now, showDollars = showDollars)
            }
        }
        DisplayStyle.DENSE -> Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            windows.forEach { window ->
                DenseWindowRow(window, loc, now, showDollars, settings.showCountdownForecast)
            }
        }
    }
}

@Composable
private fun WindowRing(window: UsageWindow, loc: Localization, now: Instant, showDollars: Boolean) {
    val colors = LocalNenpi.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        val value = ringValue(window, loc, showDollars)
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
        val detail = footerText(window, loc, now, showDollars, true)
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
    showCountdown: Boolean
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
        val footer = footerText(window, loc, now, showDollars, showCountdown)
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
    showCountdown: Boolean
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
        val footer = footerText(window, loc, now, showDollars, showCountdown)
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
                    if (cap > BigDecimal.ZERO) percentText((limit.spent.amount / cap * BigDecimal(100)).toDouble()) else "-"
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
private fun ProvidersScreen(
    graph: AppGraph,
    settings: AppSettings,
    loc: Localization,
    credentialRevision: Int,
    onCredentialsChanged: () -> Unit
) {
    val colors = LocalNenpi.current
    val scope = rememberCoroutineScope()
    val inputs = remember { mutableStateMapOf<ProviderId, String>() }
    val savedFlag = remember { mutableStateMapOf<ProviderId, Boolean>() }
    var orgInput by remember(credentialRevision) { mutableStateOf(graph.credentials.organizationID() ?: "") }

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Text(loc.t("settings.providers"), fontSize = 26.sp, fontWeight = FontWeight.Bold, color = colors.text)
        Text(loc.t("settings.keysNote"), fontSize = 12.sp, color = colors.muted)
        ProviderId.ordered.forEach { provider ->
            val hasKey = graph.credentials.hasKey(provider)
            val enabled = provider in settings.enabledProviders
            Surface(
                shape = RoundedCornerShape(22.dp),
                color = colors.surface.copy(alpha = 0.9f),
                border = BorderStroke(1.dp, colors.outline),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(loc.t(provider.labelKey), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = colors.text, modifier = Modifier.weight(1f))
                        Text(if (enabled) "ON" else "OFF", fontSize = 10.sp, color = colors.muted)
                        Spacer(Modifier.width(6.dp))
                        Switch(
                            checked = enabled,
                            onCheckedChange = { value -> scope.launch { graph.settings.setEnabled(provider, value) } }
                        )
                    }
                    if (hasKey) {
                        Text("••••••••••••", fontSize = 12.sp, color = colors.muted)
                    }
                    OutlinedTextField(
                        value = inputs[provider] ?: "",
                        onValueChange = { inputs[provider] = it },
                        modifier = Modifier.fillMaxWidth(),
                        label = { Text(loc.t("settings.apiKey")) },
                        placeholder = { Text(loc.t(keyHint(provider))) },
                        visualTransformation = PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                        singleLine = true
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Button(
                            onClick = {
                                val value = (inputs[provider] ?: "").trim()
                                if (value.isNotEmpty()) {
                                    graph.secrets.save(secretAccount(provider), value)
                                    inputs[provider] = ""
                                    savedFlag[provider] = true
                                    onCredentialsChanged()
                                }
                            },
                            enabled = !inputs[provider].isNullOrBlank()
                        ) { Text(loc.t("action.save")) }
                        if (hasKey) {
                            TextButton(onClick = {
                                graph.secrets.delete(secretAccount(provider))
                                if (provider == ProviderId.OPEN_CODE_GO) graph.secrets.delete(SecretAccounts.OPEN_CODE_ORG_ID)
                                savedFlag[provider] = false
                                onCredentialsChanged()
                            }) { Text(loc.t("action.remove")) }
                        }
                        if (savedFlag[provider] == true) {
                            Text("✓", color = colors.green, fontWeight = FontWeight.Bold)
                        }
                    }
                    if (provider == ProviderId.OPEN_CODE_GO) {
                        OutlinedTextField(
                            value = orgInput,
                            onValueChange = { orgInput = it },
                            modifier = Modifier.fillMaxWidth(),
                            label = { Text(loc.t("settings.organizationID")) },
                            singleLine = true
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = {
                                    val trimmed = orgInput.trim()
                                    if (trimmed.isEmpty()) graph.secrets.delete(SecretAccounts.OPEN_CODE_ORG_ID)
                                    else graph.secrets.save(SecretAccounts.OPEN_CODE_ORG_ID, trimmed)
                                    onCredentialsChanged()
                                }
                            ) { Text(loc.t("action.save")) }
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun SettingsScreen(graph: AppGraph, settings: AppSettings, loc: Localization) {
    val context = LocalContext.current
    val colors = LocalNenpi.current
    val scope = rememberCoroutineScope()
    val uriHandler = LocalUriHandler.current
    var notificationDenied by remember { mutableStateOf(false) }
    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            notificationDenied = false
            scope.launch {
                graph.settings.setLimitNotificationsEnabled(true)
                graph.notifications.seedFromCurrentSnapshots()
            }
        } else {
            notificationDenied = true
        }
    }
    var languageExpanded by remember { mutableStateOf(false) }
    val languages = remember { listOf("system", "en", "da", "de", "es", "fr", "it", "sv", "nb") }

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        Text(loc.t("nav.settings"), fontSize = 26.sp, fontWeight = FontWeight.Bold, color = colors.text)

        SettingsSection(loc.t("settings.theme")) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ThemeMode.entries.forEach { mode ->
                    ChoiceChip(
                        label = loc.t("theme.${mode.key}"),
                        selected = settings.themeMode == mode,
                        onClick = { scope.launch { graph.settings.setThemeMode(mode) } }
                    )
                }
            }
            Text(loc.t("settings.themeColor"), fontSize = 12.sp, color = colors.muted, modifier = Modifier.padding(top = 4.dp))
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ThemeColor.entries.forEach { color ->
                    ThemeColorChip(
                        label = loc.t("theme.color.${color.key}"),
                        swatch = themeColorSwatch(color),
                        selected = settings.themeColor == color,
                        onClick = { scope.launch { graph.settings.setThemeColor(color) } }
                    )
                }
            }
        }

        SettingsSection(loc.t("settings.language")) {
            Box {
                OutlinedButton(onClick = { languageExpanded = true }) {
                    Text(loc.t("language.${settings.language}"))
                }
                DropdownMenu(expanded = languageExpanded, onDismissRequest = { languageExpanded = false }) {
                    languages.forEach { code ->
                        DropdownMenuItem(
                            text = { Text(loc.t("language.$code")) },
                            onClick = {
                                languageExpanded = false
                                scope.launch { graph.settings.setLanguage(code) }
                            }
                        )
                    }
                }
            }
        }

        SettingsSection(loc.t("settings.displayStyle")) {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DisplayStyle.entries.forEach { style ->
                    ChoiceChip(
                        label = loc.t("display.${style.key}"),
                        selected = settings.displayStyle == style,
                        onClick = { scope.launch { graph.settings.setDisplayStyle(style) } }
                    )
                }
            }
        }

        SettingsSection(loc.t("settings.autoRefresh")) {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(0, 15, 30, 60).forEach { minutes ->
                    ChoiceChip(
                        label = if (minutes == 0) {
                            loc.t("settings.autoRefreshOff")
                        } else {
                            loc.t("settings.autoRefreshEvery", minutes.toString())
                        },
                        selected = settings.autoRefreshMinutes == minutes,
                        onClick = { scope.launch { graph.settings.setAutoRefreshMinutes(minutes) } }
                    )
                }
            }
            if (settings.limitNotificationsEnabled && settings.autoRefreshMinutes == 0) {
                Text(
                    loc.t("settings.autoRefreshNotifications"),
                    fontSize = 11.sp,
                    color = colors.muted
                )
            }
            ToggleRow(loc.t("settings.refreshOnOpen"), settings.refreshOnOpen) { enabled ->
                scope.launch { graph.settings.setRefreshOnOpen(enabled) }
            }
        }

        SettingsSection(loc.t("settings.widgetBackground")) {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                WidgetBackground.entries.forEach { background ->
                    ChoiceChip(
                        label = loc.t(
                            when (background) {
                                WidgetBackground.SOLID -> "settings.widgetBackgroundSolid"
                                WidgetBackground.SEE_THROUGH -> "settings.widgetBackgroundSeeThrough"
                            }
                        ),
                        selected = settings.widgetBackground == background,
                        onClick = { scope.launch { graph.settings.setWidgetBackground(background) } }
                    )
                }
            }
        }

        SettingsSection(loc.t("settings.appIcon")) {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                AppIconVariant.entries.forEach { variant ->
                    ChoiceChip(
                        label = loc.t(
                            when (variant) {
                                AppIconVariant.TEAL -> "settings.appIconTeal"
                                AppIconVariant.YELLOW -> "settings.appIconYellow"
                            }
                        ),
                        selected = settings.appIconVariant == variant,
                        onClick = {
                            scope.launch { graph.settings.setAppIconVariant(variant) }
                            applyAppIcon(context, variant)
                        }
                    )
                }
            }
        }

        SettingsSection(loc.t("settings.general")) {
            ToggleRow(loc.t("settings.showExtraCredits"), settings.showExtraCredits) { scope.launch { graph.settings.setShowExtraCredits(it) } }
            ToggleRow(loc.t("settings.showCountdownForecast"), settings.showCountdownForecast) { scope.launch { graph.settings.setShowCountdownForecast(it) } }
            ToggleRow(loc.t("settings.showCommandCodeDollars"), settings.showCommandCodeDollars) { scope.launch { graph.settings.setShowCommandCodeDollars(it) } }
            Text(loc.t("settings.openCodePlan"), fontSize = 13.sp, color = colors.text, modifier = Modifier.padding(top = 6.dp))
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("auto", "go", "goPlus", "goTeams").forEach { plan ->
                    ChoiceChip(
                        label = loc.t("opencode.plan.$plan"),
                        selected = settings.openCodePlan == plan,
                        onClick = { scope.launch { graph.settings.setOpenCodePlan(plan) } }
                    )
                }
            }
            ToggleRow(loc.t("settings.limitNotifications"), settings.limitNotificationsEnabled) { enabled ->
                notificationDenied = false
                if (!enabled) {
                    scope.launch {
                        graph.settings.setLimitNotificationsEnabled(false)
                        graph.notifications.onNotificationsDisabled()
                    }
                } else if (Build.VERSION.SDK_INT < 33 ||
                    ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
                ) {
                    scope.launch {
                        graph.settings.setLimitNotificationsEnabled(true)
                        graph.notifications.seedFromCurrentSnapshots()
                    }
                } else {
                    permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                }
            }
            if (notificationDenied) {
                Text(loc.t("settings.notificationsDenied"), fontSize = 11.sp, color = colors.orange)
                TextButton(onClick = {
                    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    runCatching { context.startActivity(intent) }
                }) { Text(loc.t("action.openSystemSettings")) }
            }
        }

        SettingsSection(loc.t("settings.about")) {
            Text("Nenpi ${BuildConfig.VERSION_NAME}", fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = colors.text)
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                AboutLink(loc.t("settings.aboutAuthorName")) { uriHandler.openUri("https://johansen.foo") }
                AboutBullet()
                AboutLink(loc.t("settings.aboutHomepage")) { uriHandler.openUri("https://johansen.foo") }
                AboutBullet()
                AboutLink(loc.t("settings.aboutGitHub")) { uriHandler.openUri("https://github.com/mojoaar/nenpi") }
                AboutBullet()
                AboutLink(loc.t("settings.aboutMit")) { uriHandler.openUri("https://github.com/mojoaar/nenpi/blob/main/LICENSE") }
            }
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun AboutLink(label: String, onClick: () -> Unit) {
    val colors = LocalNenpi.current
    Text(
        label,
        fontSize = 12.sp,
        fontWeight = FontWeight.Normal,
        color = colors.blue,
        modifier = Modifier.clickable(onClick = onClick)
    )
}

@Composable
private fun AboutBullet() {
    val colors = LocalNenpi.current
    Text("•", fontSize = 12.sp, fontWeight = FontWeight.Normal, color = colors.muted)
}

@Composable
private fun SettingsSection(title: String, content: @Composable () -> Unit) {
    val colors = LocalNenpi.current
    Surface(
        shape = RoundedCornerShape(22.dp),
        color = colors.surface.copy(alpha = 0.9f),
        border = BorderStroke(1.dp, colors.outline),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = colors.muted)
            content()
        }
    }
}

private fun themeColorSwatch(color: ThemeColor): Color = when (color) {
    ThemeColor.PETROL -> Color(0xFF1D5F73)
    ThemeColor.PURPLE -> Color(0xFF9D4EDD)
    ThemeColor.YELLOW -> Color(0xFFF5B700)
    ThemeColor.BLUE -> Color(0xFF3B8BEB)
    ThemeColor.RED -> Color(0xFFE85D65)
    ThemeColor.BLACK -> Color(0xFF111111)
}

@Composable
private fun ThemeColorChip(label: String, swatch: Color, selected: Boolean, onClick: () -> Unit) {
    val colors = LocalNenpi.current
    val shape = RoundedCornerShape(12.dp)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(shape)
            .background(if (selected) colors.accentMid.copy(alpha = 0.2f) else colors.elevated)
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 8.dp)
    ) {
        Box(
            Modifier
                .size(12.dp)
                .clip(CircleShape)
                .background(swatch)
        )
        Spacer(Modifier.width(6.dp))
        Text(
            label,
            fontSize = 12.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
            color = if (selected) colors.text else colors.muted
        )
    }
}

@Composable
private fun ChoiceChip(label: String, selected: Boolean, onClick: () -> Unit) {
    val colors = LocalNenpi.current
    val shape = RoundedCornerShape(12.dp)
    Box(
        Modifier
            .clip(shape)
            .background(if (selected) colors.accentMid.copy(alpha = 0.2f) else colors.elevated)
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp)
    ) {
        Text(label, fontSize = 12.sp, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal, color = if (selected) colors.text else colors.muted)
    }
}

@Composable
private fun ToggleRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    val colors = LocalNenpi.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, fontSize = 13.sp, color = colors.text, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

private fun keyHint(provider: ProviderId): String = when (provider) {
    ProviderId.COMMAND_CODE -> "COMMAND_CODE_API_KEY"
    ProviderId.OPEN_CODE_GO -> "OpenCode Go API key"
    ProviderId.DEEP_SEEK -> "DEEPSEEK_API_KEY"
}

private fun secretAccount(provider: ProviderId): String = when (provider) {
    ProviderId.COMMAND_CODE -> SecretAccounts.COMMAND_CODE
    ProviderId.OPEN_CODE_GO -> SecretAccounts.OPEN_CODE_GO
    ProviderId.DEEP_SEEK -> SecretAccounts.DEEP_SEEK
}

private fun formatMoney(money: Money): String {
    return try {
        val formatter = NumberFormat.getCurrencyInstance(Locale.US).apply {
            currency = Currency.getInstance(money.currency)
            minimumFractionDigits = 2
            maximumFractionDigits = 2
        }
        formatter.format(money.amount)
    } catch (_: Exception) {
        "${money.amount} ${money.currency}"
    }
}

private fun percentText(points: Double): String {
    return String.format(Locale.US, "%.0f%%", points)
}

private fun formatTime(instant: Instant): String {
    return DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.systemDefault()).format(instant)
}

private fun formatDate(instant: Instant): String {
    return DateTimeFormatter.ofPattern("yyyy-MM-dd").withZone(ZoneId.systemDefault()).format(instant)
}

internal fun formatResetTime(reset: Instant, now: Instant, zone: ZoneId = ZoneId.systemDefault()): String {
    val resetZoned = reset.atZone(zone)
    val sameDay = resetZoned.toLocalDate() == now.atZone(zone).toLocalDate()
    val pattern = if (sameDay) "HH:mm" else "yyyy-MM-dd HH:mm"
    return DateTimeFormatter.ofPattern(pattern).format(resetZoned)
}

private fun durationText(seconds: Long, loc: Localization): String {
    val totalMinutes = maxOf(1, ceil(seconds / 60.0).toLong())
    val days = totalMinutes / 1440
    val hours = (totalMinutes % 1440) / 60
    val minutes = totalMinutes % 60
    return when {
        days > 0 -> loc.t("duration.daysHours", days.toString(), hours.toString())
        hours > 0 -> loc.t("duration.hoursMinutes", hours.toString(), minutes.toString())
        else -> loc.t("duration.minutes", minutes.toString())
    }
}

private fun windowValueText(window: UsageWindow, loc: Localization, showDollars: Boolean): String {
    return when (val value = window.value) {
        is WindowValue.MoneyAmount -> {
            if (!showDollars) {
                val fraction = window.fraction
                if (fraction != null && fraction.isFinite()) percentText(fraction * 100.0) else "-"
            } else {
                val used = formatMoney(Money(value.used, value.currency))
                val cap = value.cap?.let { formatMoney(Money(it, value.currency)) }
                if (cap != null) loc.t("window.of", used, cap) else used
            }
        }
        is WindowValue.Percent -> percentText(value.points)
        is WindowValue.Credits -> if (showDollars) loc.t("window.left", formatMoney(value.money)) else "-"
    }
}

private fun ringValue(window: UsageWindow, loc: Localization, showDollars: Boolean): String {
    if (window.isBalanceOnly) {
        val value = window.value as WindowValue.Credits
        return formatMoney(value.money)
    }
    return window.fraction?.takeIf { it.isFinite() }?.let { percentText(it * 100.0) }
        ?: if (window.value is WindowValue.Percent) percentText((window.value as WindowValue.Percent).points) else "-"
}

private fun footerText(window: UsageWindow, loc: Localization, now: Instant, showDollars: Boolean, showCountdown: Boolean): String {
    val pieces = mutableListOf<String>()
    when (window.level) {
        UsageLevel.REACHED -> pieces += loc.t("window.limitReached")
        UsageLevel.WARNING -> pieces += loc.t("window.almostAtLimit")
        UsageLevel.NORMAL -> Unit
    }
    if (showDollars && window.value is WindowValue.MoneyAmount) {
        val value = window.value as WindowValue.MoneyAmount
        val remaining = value.remaining
        if (remaining != null) pieces += loc.t("window.left", formatMoney(Money(remaining, value.currency)))
    }
    window.resetAt?.let { reset ->
        val base = loc.t("window.reset", formatResetTime(reset, now))
        if (showCountdown && reset.isAfter(now)) {
            pieces += "$base (${loc.t("window.resetIn", durationText(reset.epochSecond - now.epochSecond, loc))})"
        } else {
            pieces += base
        }
    }
    return pieces.joinToString(" · ")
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
private fun PlanPill(text: String) {
    val colors = LocalNenpi.current
    Box(
        Modifier
            .padding(start = 8.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(colors.accentMid.copy(alpha = 0.18f))
            .padding(horizontal = 7.dp, vertical = 2.dp)
    ) {
        Text(text.uppercase(), fontSize = 9.sp, fontWeight = FontWeight.SemiBold, color = colors.accentStart, letterSpacing = 0.4.sp)
    }
}
