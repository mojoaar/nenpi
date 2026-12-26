package dev.mojoaar.nenpi.data

import android.content.Context
import dev.mojoaar.nenpi.domain.LimitAlertState
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

class LimitAlertStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("nenpi_limit_alerts", Context.MODE_PRIVATE)
    private val json = Json { ignoreUnknownKeys = true }

    fun load(): LimitAlertState {
        val raw = prefs.getString(KEY_STATE, null) ?: return LimitAlertState()
        return runCatching { json.decodeFromString<LimitAlertState>(raw) }.getOrNull() ?: LimitAlertState()
    }

    fun save(state: LimitAlertState) {
        prefs.edit().putString(KEY_STATE, json.encodeToString(state)).apply()
    }

    var scheduledResetWorkNames: Set<String>
        get() = prefs.getStringSet(KEY_RESET_WORK, emptySet())?.toSet() ?: emptySet()
        set(value) {
            prefs.edit().putStringSet(KEY_RESET_WORK, value).apply()
        }

    private companion object {
        const val KEY_STATE = "limit_alert_state"
        const val KEY_RESET_WORK = "scheduled_reset_work"
    }
}
