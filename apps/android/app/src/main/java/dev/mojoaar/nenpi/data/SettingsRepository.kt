package dev.mojoaar.nenpi.data

import android.content.Context
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.core.stringSetPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import dev.mojoaar.nenpi.domain.AppIconVariant
import dev.mojoaar.nenpi.domain.DisplayStyle
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ThemeColor
import dev.mojoaar.nenpi.domain.ThemeMode
import dev.mojoaar.nenpi.domain.WidgetBackground
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

private val Context.dataStore by preferencesDataStore(name = "nenpi_settings")

data class AppSettings(
    val themeMode: ThemeMode = ThemeMode.AUTO,
    val language: String = "system",
    val enabledProviders: Set<ProviderId> = setOf(ProviderId.COMMAND_CODE, ProviderId.OPEN_CODE_GO),
    val showExtraCredits: Boolean = true,
    val showCountdownForecast: Boolean = true,
    val showCommandCodeDollars: Boolean = true,
    val openCodePlan: String = "auto",
    val displayStyle: DisplayStyle = DisplayStyle.CARDS,
    val autoRefreshMinutes: Int = 15,
    val limitNotificationsEnabled: Boolean = false,
    val refreshOnOpen: Boolean = true,
    val widgetBackground: WidgetBackground = WidgetBackground.SOLID,
    val appIconVariant: AppIconVariant = AppIconVariant.TEAL,
    val themeColor: ThemeColor = ThemeColor.PETROL
)

class SettingsRepository(private val context: Context) {
    private object Keys {
        val theme = stringPreferencesKey("theme")
        val language = stringPreferencesKey("language")
        val enabled = stringSetPreferencesKey("enabled_providers")
        val showExtra = booleanPreferencesKey("show_extra_credits")
        val showForecast = booleanPreferencesKey("show_countdown_forecast")
        val showDollars = booleanPreferencesKey("show_command_code_dollars")
        val openCodePlan = stringPreferencesKey("open_code_plan")
        val displayStyle = stringPreferencesKey("display_style")
        val autoRefresh = intPreferencesKey("auto_refresh_minutes")
        val limitNotifications = booleanPreferencesKey("limit_notifications_enabled")
        val refreshOnOpen = booleanPreferencesKey("refresh_on_open")
        val widgetBackground = stringPreferencesKey("widget_background")
        val appIconVariant = stringPreferencesKey("app_icon_variant")
        val themeColor = stringPreferencesKey("theme_color")
    }

    val settings: Flow<AppSettings> = context.dataStore.data.map { prefs ->
        val enabled = prefs[Keys.enabled]
            ?.mapNotNull(ProviderId::fromKey)
            ?.toSet()
            ?: setOf(ProviderId.COMMAND_CODE, ProviderId.OPEN_CODE_GO)
        AppSettings(
            themeMode = prefs[Keys.theme]
                ?.let { key -> ThemeMode.entries.firstOrNull { it.key == key } }
                ?: ThemeMode.AUTO,
            language = prefs[Keys.language] ?: "system",
            enabledProviders = enabled,
            showExtraCredits = prefs[Keys.showExtra] ?: true,
            showCountdownForecast = prefs[Keys.showForecast] ?: true,
            showCommandCodeDollars = prefs[Keys.showDollars] ?: true,
            openCodePlan = prefs[Keys.openCodePlan] ?: "auto",
            displayStyle = prefs[Keys.displayStyle]
                ?.let { key -> DisplayStyle.entries.firstOrNull { it.key == key } }
                ?: DisplayStyle.CARDS,
            autoRefreshMinutes = (prefs[Keys.autoRefresh] ?: 15)
                .takeIf { it == 0 || it == 15 || it == 30 || it == 60 } ?: 15,
            limitNotificationsEnabled = prefs[Keys.limitNotifications] ?: false,
            refreshOnOpen = prefs[Keys.refreshOnOpen] ?: true,
            widgetBackground = prefs[Keys.widgetBackground]
                ?.let(WidgetBackground::fromKey)
                ?: WidgetBackground.SOLID,
            appIconVariant = prefs[Keys.appIconVariant]
                ?.let(AppIconVariant::fromKey)
                ?: AppIconVariant.TEAL,
            themeColor = prefs[Keys.themeColor]
                ?.let(ThemeColor::fromKey)
                ?: ThemeColor.PETROL
        )
    }

    suspend fun setThemeMode(mode: ThemeMode) {
        context.dataStore.edit { it[Keys.theme] = mode.key }
    }

    suspend fun setLanguage(code: String) {
        context.dataStore.edit { it[Keys.language] = code }
    }

    suspend fun setEnabled(provider: ProviderId, enabled: Boolean) {
        context.dataStore.edit { prefs ->
            val current = prefs[Keys.enabled]
                ?.mapNotNull(ProviderId::fromKey)
                ?.toMutableSet()
                ?: mutableSetOf(ProviderId.COMMAND_CODE, ProviderId.OPEN_CODE_GO)
            if (enabled) current.add(provider) else current.remove(provider)
            prefs[Keys.enabled] = current.map { it.key }.toSet()
        }
    }

    suspend fun setShowExtraCredits(value: Boolean) {
        context.dataStore.edit { it[Keys.showExtra] = value }
    }

    suspend fun setShowCountdownForecast(value: Boolean) {
        context.dataStore.edit { it[Keys.showForecast] = value }
    }

    suspend fun setShowCommandCodeDollars(value: Boolean) {
        context.dataStore.edit { it[Keys.showDollars] = value }
    }

    suspend fun setOpenCodePlan(plan: String) {
        context.dataStore.edit { it[Keys.openCodePlan] = plan }
    }

    suspend fun setDisplayStyle(style: DisplayStyle) {
        context.dataStore.edit { it[Keys.displayStyle] = style.key }
    }

    suspend fun setAutoRefreshMinutes(minutes: Int) {
        val normalized = minutes.takeIf { it == 0 || it == 15 || it == 30 || it == 60 } ?: 15
        context.dataStore.edit { it[Keys.autoRefresh] = normalized }
    }

    suspend fun setLimitNotificationsEnabled(enabled: Boolean) {
        context.dataStore.edit { it[Keys.limitNotifications] = enabled }
    }

    suspend fun setRefreshOnOpen(enabled: Boolean) {
        context.dataStore.edit { it[Keys.refreshOnOpen] = enabled }
    }

    suspend fun setWidgetBackground(background: WidgetBackground) {
        context.dataStore.edit { it[Keys.widgetBackground] = background.key }
    }

    suspend fun setAppIconVariant(variant: AppIconVariant) {
        context.dataStore.edit { it[Keys.appIconVariant] = variant.key }
    }

    suspend fun setThemeColor(color: ThemeColor) {
        context.dataStore.edit { it[Keys.themeColor] = color.key }
    }
}
