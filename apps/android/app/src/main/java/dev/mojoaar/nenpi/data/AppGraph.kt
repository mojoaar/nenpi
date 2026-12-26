package dev.mojoaar.nenpi.data

import android.content.Context
import dev.mojoaar.nenpi.data.network.OkHttpApiClient
import dev.mojoaar.nenpi.data.providers.CommandCodeProvider
import dev.mojoaar.nenpi.data.providers.DeepSeekProvider
import dev.mojoaar.nenpi.data.providers.OpenCodeProvider
import dev.mojoaar.nenpi.data.providers.ProviderException
import dev.mojoaar.nenpi.domain.CardState
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderCredential
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.UsageForecastCalculator
import dev.mojoaar.nenpi.notifications.LimitNotificationManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.first
import java.time.Instant

class CredentialsResolver(private val secrets: SecretStore) {
    fun credentials(provider: ProviderId): ProviderCredential? {
        val key = secrets.get(secretAccount(provider))?.trim().orEmpty()
        if (key.isEmpty()) return null
        val orgID = if (provider == ProviderId.OPEN_CODE_GO) {
            secrets.get(SecretAccounts.OPEN_CODE_ORG_ID)?.trim()?.takeIf { it.isNotEmpty() }
        } else {
            null
        }
        return ProviderCredential(apiKey = key, orgID = orgID)
    }

    fun hasKey(provider: ProviderId): Boolean = !secrets.get(secretAccount(provider)).isNullOrBlank()

    fun organizationID(): String? =
        secrets.get(SecretAccounts.OPEN_CODE_ORG_ID)?.trim()?.takeIf { it.isNotEmpty() }

    private fun secretAccount(provider: ProviderId): String = when (provider) {
        ProviderId.COMMAND_CODE -> SecretAccounts.COMMAND_CODE
        ProviderId.OPEN_CODE_GO -> SecretAccounts.OPEN_CODE_GO
        ProviderId.DEEP_SEEK -> SecretAccounts.DEEP_SEEK
    }
}

class UsageRepository(
    private val settings: SettingsRepository,
    private val credentials: CredentialsResolver,
    private val cache: SnapshotCache,
    private val providers: Map<ProviderId, suspend (ProviderCredential, Instant) -> ProviderSnapshot>
) {
    fun cachedSnapshots(): Map<ProviderId, ProviderSnapshot> = cache.load()

    fun removeCachedSnapshot(provider: ProviderId) {
        cache.remove(provider)
    }

    fun initialCards(enabled: Set<ProviderId>): Map<ProviderId, ProviderCardState> {
        val cached = cache.load()
        return ProviderId.ordered.filter { it in enabled }.associateWith { id ->
            val snapshot = if (credentials.hasKey(id)) cached[id] else null
            if (snapshot != null) {
                ProviderCardState(id, snapshot, CardState.OK)
            } else {
                ProviderCardState(id, null, CardState.MISSING_KEY, "state.missingKey")
            }
        }
    }

    suspend fun refreshAll(now: Instant = Instant.now()): Map<ProviderId, ProviderCardState> {
        val prefs = settings.settings.first()
        val enabled = prefs.enabledProviders
        val previous = cache.load()
        val updatedCache = previous.filterKeys { it in enabled }.toMutableMap()
        val results = coroutineScope {
            ProviderId.ordered.filter { it in enabled }.map { id ->
                async(Dispatchers.IO) {
                    refreshOne(id, credentials.credentials(id), previous[id], now)
                }
            }.awaitAll()
        }.associateBy { it.provider }
        results.values.forEach { card ->
            when {
                card.state == CardState.OK && card.snapshot != null -> updatedCache[card.provider] = card.snapshot
                card.state == CardState.MISSING_KEY -> updatedCache.remove(card.provider)
            }
        }
        cache.save(updatedCache)
        return results
    }

    private suspend fun refreshOne(
        provider: ProviderId,
        credential: ProviderCredential?,
        cached: ProviderSnapshot?,
        now: Instant
    ): ProviderCardState {
        if (credential == null) {
            return ProviderCardState(provider, null, CardState.MISSING_KEY, "state.missingKey")
        }
        return try {
            val snapshot = providers.getValue(provider)(credential, now)
            val forecasts = UsageForecastCalculator.forecasts(snapshot, cached)
            ProviderCardState(provider, snapshot, CardState.OK, forecasts = forecasts)
        } catch (error: ProviderException) {
            if (cached != null) {
                ProviderCardState(provider, cached, CardState.STALE, error.kind.messageKey, cached.updatedAt)
            } else {
                ProviderCardState(provider, null, CardState.ERROR, error.kind.messageKey)
            }
        } catch (_: Exception) {
            if (cached != null) {
                ProviderCardState(provider, cached, CardState.STALE, "error.unknown", cached.updatedAt)
            } else {
                ProviderCardState(provider, null, CardState.ERROR, "error.unknown")
            }
        }
    }
}

class AppGraph(context: Context) {
    val settings = SettingsRepository(context)
    val secrets: SecretStore = AndroidSecretStore(context)
    val credentials = CredentialsResolver(secrets)
    private val apiClient = OkHttpApiClient()
    private val commandCode = CommandCodeProvider(apiClient)
    private val openCode = OpenCodeProvider(apiClient)
    private val deepSeek = DeepSeekProvider(apiClient)
    val cache = SnapshotCache(context)
    val usage = UsageRepository(
        settings = settings,
        credentials = credentials,
        cache = cache,
        providers = mapOf(
            ProviderId.COMMAND_CODE to { credential, now -> commandCode.fetch(credential, now) },
            ProviderId.OPEN_CODE_GO to { credential, now -> openCode.fetch(credential, now) },
            ProviderId.DEEP_SEEK to { credential, now -> deepSeek.fetch(credential, now) }
        )
    )
    val notifications = LimitNotificationManager(context, usage)
}
