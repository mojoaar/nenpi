package dev.mojoaar.nenpi.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import dev.mojoaar.nenpi.data.AppGraph
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.widget.updateGlanceWidgets
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant

internal class DashboardViewModel(private val graph: AppGraph) : ViewModel() {
    var cards by mutableStateOf<Map<ProviderId, ProviderCardState>>(emptyMap())
        private set
    var refreshing by mutableStateOf(false)
        private set
    var refreshError by mutableStateOf<String?>(null)
        private set
    var now by mutableStateOf(Instant.now())
        private set
    var credentialRevision by mutableIntStateOf(0)
        private set

    private var lastInitializedKey: Pair<Set<ProviderId>, Int>? = null
    private var didInitialRefresh = false

    fun tickNow() {
        now = Instant.now()
    }

    fun onCredentialsChanged(context: Context) {
        credentialRevision++
        val appContext = context.applicationContext
        viewModelScope.launch {
            updateGlanceWidgets(appContext)
        }
    }

    suspend fun syncForConfig(
        context: Context,
        enabledProviders: Set<ProviderId>,
        refreshOnOpen: Boolean,
        fallbackError: String
    ) {
        val key = enabledProviders to credentialRevision
        if (lastInitializedKey == key) return
        lastInitializedKey = key
        cards = graph.usage.initialCards(enabledProviders)
        if (didInitialRefresh || refreshOnOpen) {
            refresh(context, fallbackError)
        }
        didInitialRefresh = true
    }

    fun refresh(context: Context, fallbackError: String) {
        if (refreshing) return
        refreshing = true
        refreshError = null
        val appContext = context.applicationContext
        viewModelScope.launch {
            val currentNow = Instant.now()
            now = currentNow
            try {
                val refreshed = graph.usage.refreshAll(currentNow)
                cards = refreshed
                withContext(Dispatchers.IO) {
                    val latestSettings = graph.settings.settings.first()
                    val latestLoc = Localization.load(appContext, latestSettings.language)
                    graph.notifications.processSnapshots(
                        refreshed.values.mapNotNull { it.snapshot },
                        latestSettings,
                        latestLoc
                    )
                }
                updateGlanceWidgets(appContext)
            } catch (e: Exception) {
                refreshError = e.message ?: fallbackError
            }
            now = Instant.now()
            refreshing = false
        }
    }

    companion object {
        fun factory(graph: AppGraph): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T = DashboardViewModel(graph) as T
        }
    }
}
