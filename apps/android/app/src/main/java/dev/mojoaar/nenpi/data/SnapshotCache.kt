package dev.mojoaar.nenpi.data

import android.content.Context
import android.util.Log
import dev.mojoaar.nenpi.domain.MoatStatus
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.PrepaidBalanceBreakdown
import dev.mojoaar.nenpi.domain.ProviderDetails
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.SpendLimit
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.math.BigDecimal
import java.time.Instant

@Serializable
private data class MoneyDto(val amount: String, val currency: String)

@Serializable
private data class WindowDto(
  val id: String,
  val kind: String,
  val used: MoneyDto? = null,
  val cap: MoneyDto? = null,
  val remaining: MoneyDto? = null,
  val credits: MoneyDto? = null,
  val points: Double? = null,
  val resetAt: Long? = null,
  val isLimited: Boolean = false
)

@Serializable
private data class BreakdownDto(val granted: MoneyDto, val toppedUp: MoneyDto)

@Serializable
private data class MoatDto(
  val interval: String? = null,
  val currentPeriodEnd: Long? = null,
  val cancelAtPeriodEnd: Boolean = false,
  val savings: MoneyDto? = null
)

@Serializable
private data class SpendLimitDto(
  val scope: String? = null,
  val modelLabel: String? = null,
  val limit: MoneyDto,
  val spent: MoneyDto,
  val isLimited: Boolean = false,
  val resetAt: Long? = null,
  val resetInterval: String? = null
)

@Serializable
private data class DetailsDto(
  val purchasedCredits: MoneyDto? = null,
  val freeCredits: MoneyDto? = null,
  val belowThreshold: Boolean = false,
  val creditThreshold: MoneyDto? = null,
  val moat: MoatDto? = null,
  val spendLimits: List<SpendLimitDto> = emptyList(),
  val accountOrgID: String? = null,
  val balanceUnavailable: Boolean = false,
  val balanceBreakdowns: List<BreakdownDto> = emptyList()
)

@Serializable
private data class SnapshotDto(
  val provider: String,
  val planName: String? = null,
  val accountName: String? = null,
  val windows: List<WindowDto>,
  val updatedAt: Long,
  val details: DetailsDto? = null
)

@Serializable
private data class CacheDto(val snapshots: List<SnapshotDto>)

class SnapshotCache(private val file: File) {
  constructor(context: Context) : this(File(context.filesDir, "usage-cache.json"))

  private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

  @Synchronized
  fun load(): Map<ProviderId, ProviderSnapshot> {
    if (!file.exists()) return emptyMap()
    return try {
      val decoded = json.decodeFromString<CacheDto>(file.readText())
      decoded.snapshots.mapNotNull { dto ->
        val provider = ProviderId.fromKey(dto.provider) ?: return@mapNotNull null
        val snapshot = ProviderSnapshot(
          provider = provider,
          planName = dto.planName,
          accountName = dto.accountName,
          windows = dto.windows.mapNotNull { w ->
            val id = WindowId.entries.firstOrNull { it.key == w.id } ?: return@mapNotNull null
            val value = when (w.kind) {
              "money" -> WindowValue.MoneyAmount(
                used = w.used?.decimal() ?: BigDecimal.ZERO,
                cap = w.cap?.decimal(),
                remaining = w.remaining?.decimal(),
                currency = w.used?.currency ?: "USD"
              )
              "percent" -> WindowValue.Percent(w.points ?: 0.0)
              "credits" -> w.credits?.let { WindowValue.Credits(Money(it.decimal(), it.currency)) }
              else -> null
            } ?: return@mapNotNull null
            UsageWindow(
              id = id,
              value = value,
              resetAt = w.resetAt?.let { Instant.ofEpochMilli(it) },
              isLimited = w.isLimited
            )
          },
          updatedAt = Instant.ofEpochMilli(dto.updatedAt),
          details = dto.details?.toDomain()
        )
        provider to snapshot
      }.toMap()
    } catch (error: Exception) {
      runCatching { Log.w("NenpiSnapshotCache", "Failed to load snapshot cache", error) }
      emptyMap()
    }
  }

  @Synchronized
  fun save(snapshots: Map<ProviderId, ProviderSnapshot>): Boolean {
    return try {
      file.parentFile?.mkdirs()
      val dto = CacheDto(snapshots.values.sortedBy { it.provider.ordinal }.map { it.toDto() })
      val temp = File(file.parentFile, "${file.name}.tmp")
      temp.writeText(json.encodeToString(dto))
      if (file.exists()) file.delete()
      temp.renameTo(file)
      true
    } catch (error: Exception) {
      runCatching { Log.w("NenpiSnapshotCache", "Failed to save snapshot cache", error) }
      false
    }
  }

  @Synchronized
  fun remove(provider: ProviderId): Boolean {
    val current = load().toMutableMap()
    if (current.remove(provider) == null) return true
    return save(current)
  }

  private fun ProviderSnapshot.toDto(): SnapshotDto = SnapshotDto(
    provider = provider.key,
    planName = planName,
    accountName = accountName,
    windows = windows.map { window ->
      when (val value = window.value) {
        is WindowValue.MoneyAmount -> WindowDto(
          id = window.id.key,
          kind = "money",
          used = MoneyDto(value.used.toPlainString(), value.currency),
          cap = value.cap?.let { MoneyDto(it.toPlainString(), value.currency) },
          remaining = value.remaining?.let { MoneyDto(it.toPlainString(), value.currency) },
          resetAt = window.resetAt?.toEpochMilli(),
          isLimited = window.isLimited
        )
        is WindowValue.Percent -> WindowDto(
          id = window.id.key,
          kind = "percent",
          points = value.points,
          resetAt = window.resetAt?.toEpochMilli(),
          isLimited = window.isLimited
        )
        is WindowValue.Credits -> WindowDto(
          id = window.id.key,
          kind = "credits",
          credits = MoneyDto(value.money.amount.toPlainString(), value.money.currency),
          resetAt = window.resetAt?.toEpochMilli(),
          isLimited = window.isLimited
        )
      }
    },
    updatedAt = updatedAt.toEpochMilli(),
    details = details?.toDto()
  )

  private fun ProviderDetails.toDto(): DetailsDto = DetailsDto(
    purchasedCredits = purchasedCredits?.toDto(),
    freeCredits = freeCredits?.toDto(),
    belowThreshold = belowThreshold,
    creditThreshold = creditThreshold?.toDto(),
    moat = moat?.let {
      MoatDto(
        interval = it.interval,
        currentPeriodEnd = it.currentPeriodEnd?.toEpochMilli(),
        cancelAtPeriodEnd = it.cancelAtPeriodEnd,
        savings = it.savings?.toDto()
      )
    },
    spendLimits = spendLimits.map {
      SpendLimitDto(
        scope = it.scope,
        modelLabel = it.modelLabel,
        limit = it.limit.toDto(),
        spent = it.spent.toDto(),
        isLimited = it.isLimited,
        resetAt = it.resetAt?.toEpochMilli(),
        resetInterval = it.resetInterval
      )
    },
    accountOrgID = accountOrgID,
    balanceUnavailable = balanceUnavailable,
    balanceBreakdowns = balanceBreakdowns.map {
      BreakdownDto(it.granted.toDto(), it.toppedUp.toDto())
    }
  )

  private fun DetailsDto.toDomain(): ProviderDetails = ProviderDetails(
    purchasedCredits = purchasedCredits?.toDomain(),
    freeCredits = freeCredits?.toDomain(),
    belowThreshold = belowThreshold,
    creditThreshold = creditThreshold?.toDomain(),
    moat = moat?.let {
      MoatStatus(
        interval = it.interval,
        currentPeriodEnd = it.currentPeriodEnd?.let { ms -> Instant.ofEpochMilli(ms) },
        cancelAtPeriodEnd = it.cancelAtPeriodEnd,
        savings = it.savings?.toDomain()
      )
    },
    spendLimits = spendLimits.map {
      SpendLimit(
        scope = it.scope,
        modelLabel = it.modelLabel,
        limit = it.limit.toDomain(),
        spent = it.spent.toDomain(),
        isLimited = it.isLimited,
        resetAt = it.resetAt?.let { ms -> Instant.ofEpochMilli(ms) },
        resetInterval = it.resetInterval
      )
    },
    accountOrgID = accountOrgID,
    balanceUnavailable = balanceUnavailable,
    balanceBreakdowns = balanceBreakdowns.map {
      PrepaidBalanceBreakdown(it.granted.toDomain(), it.toppedUp.toDomain())
    }
  )

  private fun Money.toDto(): MoneyDto = MoneyDto(amount.toPlainString(), currency)
  private fun MoneyDto.toDomain(): Money = Money(decimal(), currency)
  private fun MoneyDto.decimal(): BigDecimal = BigDecimal(amount)
}
