package dev.mojoaar.nenpi.data

import dev.mojoaar.nenpi.data.providers.ProviderErrorKind
import dev.mojoaar.nenpi.data.providers.ProviderException
import dev.mojoaar.nenpi.domain.CardState
import dev.mojoaar.nenpi.domain.ProviderCredential
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.time.Instant

private class FakeRepoSecretStore : SecretStore {
    private val map = mutableMapOf<String, String>()
    private val errors = mutableSetOf<String>()
    override fun get(account: String): String? = map[account]
    override fun save(account: String, value: String) {
        map[account] = value
        errors.remove(account)
    }
    override fun delete(account: String) {
        map.remove(account)
        errors.remove(account)
    }
    override fun hadReadError(account: String): Boolean = account in errors
    fun markReadError(account: String) { errors.add(account) }
}

class UsageRepositoryTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    private val now = Instant.parse("2026-12-28T12:00:00Z")

    private fun sampleSnapshot(provider: ProviderId, points: Double, updatedAt: Instant = now): ProviderSnapshot =
        ProviderSnapshot(
            provider = provider,
            updatedAt = updatedAt,
            windows = listOf(UsageWindow(WindowId.FIVE_HOUR, WindowValue.Percent(points)))
        )

    @Test fun refreshAllPrunesDisabledAndMissingKeyAndKeepsStaleOnError() = runBlocking {
        val cache = SnapshotCache(tempFolder.newFile("cache.json"))
        cache.save(
            mapOf(
                ProviderId.COMMAND_CODE to sampleSnapshot(ProviderId.COMMAND_CODE, 40.0, now.minusSeconds(300)),
                ProviderId.OPEN_CODE_GO to sampleSnapshot(ProviderId.OPEN_CODE_GO, 55.0, now.minusSeconds(300)),
                ProviderId.DEEP_SEEK to sampleSnapshot(ProviderId.DEEP_SEEK, 10.0, now.minusSeconds(300))
            )
        )
        val secrets = FakeRepoSecretStore().apply {
            save(SecretAccounts.COMMAND_CODE, "cc-key")
        }
        val repo = UsageRepository(
            enabledProviders = { setOf(ProviderId.COMMAND_CODE, ProviderId.OPEN_CODE_GO) },
            credentials = CredentialsResolver(secrets),
            cache = cache,
            providers = mapOf(
                ProviderId.COMMAND_CODE to { _: ProviderCredential, _: Instant ->
                    throw ProviderException(ProviderErrorKind.NETWORK)
                },
                ProviderId.OPEN_CODE_GO to { _: ProviderCredential, _: Instant ->
                    sampleSnapshot(ProviderId.OPEN_CODE_GO, 10.0, now)
                }
            )
        )

        val cards = repo.refreshAll(now)
        assertEquals(CardState.STALE, cards[ProviderId.COMMAND_CODE]?.state)
        assertEquals("error.network", cards[ProviderId.COMMAND_CODE]?.errorKey)
        assertEquals(CardState.MISSING_KEY, cards[ProviderId.OPEN_CODE_GO]?.state)

        val persisted = cache.load()
        assertEquals(setOf(ProviderId.COMMAND_CODE), persisted.keys)
    }

    @Test fun refreshOneReportsKeychainDeniedWhenSecretStoreHadReadError() = runBlocking {
        val cache = SnapshotCache(tempFolder.newFile("cache2.json"))
        val secrets = FakeRepoSecretStore().apply {
            markReadError(SecretAccounts.COMMAND_CODE)
        }
        val repo = UsageRepository(
            enabledProviders = { setOf(ProviderId.COMMAND_CODE) },
            credentials = CredentialsResolver(secrets),
            cache = cache,
            providers = emptyMap()
        )

        val initial = repo.initialCards(setOf(ProviderId.COMMAND_CODE))
        assertEquals(CardState.ERROR, initial[ProviderId.COMMAND_CODE]?.state)
        assertEquals("error.keychainDenied", initial[ProviderId.COMMAND_CODE]?.errorKey)

        val refreshed = repo.refreshAll(now)
        assertEquals(CardState.ERROR, refreshed[ProviderId.COMMAND_CODE]?.state)
        assertEquals("error.keychainDenied", refreshed[ProviderId.COMMAND_CODE]?.errorKey)
        assertNull(refreshed[ProviderId.COMMAND_CODE]?.snapshot)
    }
}
