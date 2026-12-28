package dev.mojoaar.nenpi.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import dev.mojoaar.nenpi.BuildConfig
import dev.mojoaar.nenpi.applyAppIcon
import dev.mojoaar.nenpi.data.AppGraph
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.domain.DisplayStyle
import dev.mojoaar.nenpi.domain.ThemeColor
import dev.mojoaar.nenpi.domain.ThemeMode
import dev.mojoaar.nenpi.domain.WidgetBackground
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun SettingsScreen(graph: AppGraph, settings: AppSettings, loc: Localization) {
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
                withContext(Dispatchers.IO) { graph.notifications.seedFromCurrentSnapshots() }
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
                                WidgetBackground.TRANSPARENT -> "settings.widgetBackgroundTransparent"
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
                ThemeColor.entries.forEach { colorChoice ->
                    ThemeColorChip(
                        label = loc.t("theme.color.${colorChoice.key}"),
                        swatch = themeColorSwatch(colorChoice),
                        selected = settings.appIconVariant == colorChoice,
                        onClick = {
                            scope.launch { graph.settings.setAppIconVariant(colorChoice) }
                            applyAppIcon(context, colorChoice)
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
                        withContext(Dispatchers.IO) { graph.notifications.onNotificationsDisabled() }
                    }
                } else if (Build.VERSION.SDK_INT < 33 ||
                    ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
                ) {
                    scope.launch {
                        graph.settings.setLimitNotificationsEnabled(true)
                        withContext(Dispatchers.IO) { graph.notifications.seedFromCurrentSnapshots() }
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
                AboutLink(loc.t("settings.aboutPrivacy")) { uriHandler.openUri("https://nenpi.johansen.foo/privacy/") }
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
