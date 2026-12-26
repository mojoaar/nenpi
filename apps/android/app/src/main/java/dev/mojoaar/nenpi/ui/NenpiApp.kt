package dev.mojoaar.nenpi.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import dev.mojoaar.nenpi.NenpiApplication
import dev.mojoaar.nenpi.R
import dev.mojoaar.nenpi.data.AppGraph
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import dev.mojoaar.nenpi.ui.theme.NenpiTheme
import dev.mojoaar.nenpi.widget.updateGlanceWidgets
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import java.time.Instant

@Composable
fun NenpiApp(graph: AppGraph) {
    val nullableSettings by graph.settings.settings.collectAsState(initial = null)
    val settings = nullableSettings ?: return
    val context = LocalContext.current.applicationContext
    val loc = remember(settings.language) { Localization.load(context, settings.language) }

    NenpiTheme(settings.themeMode, settings.themeColor) {
        val colors = LocalNenpi.current
        var tab by rememberSaveable { mutableIntStateOf(0) }
        var cards by remember { mutableStateOf<Map<ProviderId, ProviderCardState>>(emptyMap()) }
        var refreshing by remember { mutableStateOf(false) }
        var refreshError by remember { mutableStateOf<String?>(null) }
        var now by remember { mutableStateOf(Instant.now()) }
        var credentialRevision by remember { mutableIntStateOf(0) }
        val scope = rememberCoroutineScope()

        val updatedAt = remember(cards) {
            cards.values.mapNotNull { it.snapshot?.updatedAt }.maxOrNull()
        }

        fun refresh() {
            if (refreshing) return
            refreshing = true
            refreshError = null
            scope.launch {
                val currentNow = Instant.now()
                now = currentNow
                try {
                    val refreshed = graph.usage.refreshAll(currentNow)
                    cards = refreshed
                    val latestSettings = graph.settings.settings.first()
                    val latestLoc = Localization.load(context, latestSettings.language)
                    graph.notifications.processSnapshots(
                        refreshed.values.mapNotNull { it.snapshot },
                        latestSettings,
                        latestLoc
                    )
                    updateGlanceWidgets(context)
                } catch (e: Exception) {
                    refreshError = e.message ?: loc.t("error.unknown")
                }
                now = Instant.now()
                refreshing = false
            }
        }

        LaunchedEffect(Unit) {
            while (true) {
                delay(60_000L)
                now = Instant.now()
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
            now = Instant.now()
            if (firstResume) {
                firstResume = false
            } else if (settings.refreshOnOpen) {
                refresh()
            }
        }

        val widgetStateKey = remember(settings) { WidgetSettingsKey.from(settings) }
        var previousWidgetKey by remember { mutableStateOf<WidgetSettingsKey?>(null) }
        LaunchedEffect(widgetStateKey) {
            val prev = previousWidgetKey
            previousWidgetKey = widgetStateKey
            if (prev != null && prev != widgetStateKey) {
                updateGlanceWidgets(context)
            }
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
                            now = now,
                            refreshError = refreshError,
                            onRefresh = { refresh() },
                            onOpenProviders = { tab = 1 }
                        )
                        1 -> ProvidersScreen(
                            graph = graph,
                            settings = settings,
                            loc = loc,
                            credentialRevision = credentialRevision,
                            onCredentialsChanged = {
                                credentialRevision++
                                scope.launch { updateGlanceWidgets(context) }
                            }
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

private data class WidgetSettingsKey(
    val themeMode: Any,
    val themeColor: Any,
    val language: String,
    val enabledProviders: Set<ProviderId>,
    val showCommandCodeDollars: Boolean,
    val openCodePlan: String,
    val widgetBackground: Any
) {
    companion object {
        fun from(s: AppSettings) = WidgetSettingsKey(
            s.themeMode,
            s.themeColor,
            s.language,
            s.enabledProviders,
            s.showCommandCodeDollars,
            s.openCodePlan,
            s.widgetBackground
        )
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
            .clearAndSetSemantics {}
    )
}

@Composable
internal fun BrandMark(size: Dp = 34.dp) {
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
