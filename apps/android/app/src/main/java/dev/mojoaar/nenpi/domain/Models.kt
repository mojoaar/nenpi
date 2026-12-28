package dev.mojoaar.nenpi.domain

import java.math.BigDecimal
import java.time.Instant

enum class ProviderId(val key: String, val labelKey: String) {
  COMMAND_CODE("commandCode", "provider.commandCode"),
  OPEN_CODE_GO("openCodeGo", "provider.openCodeGo"),
  DEEP_SEEK("deepSeek", "provider.deepSeek");

  companion object {
    val ordered = listOf(COMMAND_CODE, OPEN_CODE_GO, DEEP_SEEK)
    fun fromKey(key: String): ProviderId? = entries.firstOrNull { it.key == key }
  }
}

enum class WindowId(val key: String, val labelKey: String) {
  ROLLING("rolling", "window.rolling"),
  FIVE_HOUR("fiveHour", "window.fiveHour"),
  WEEKLY("weekly", "window.weekly"),
  MONTHLY("monthly", "window.monthly"),
  BALANCE_USD("balanceUSD", "window.balanceUSD"),
  BALANCE_CNY("balanceCNY", "window.balanceCNY")
}

enum class UsageLevel { NORMAL, WARNING, REACHED }

enum class ThemeMode(val key: String) { AUTO("auto"), LIGHT("light"), DARK("dark") }

enum class ThemeColor(val key: String) {
  PETROL("petrol"), PURPLE("purple"), YELLOW("yellow"), BLUE("blue"), RED("red"), BLACK("black");

  companion object {
    fun fromKey(key: String): ThemeColor? = entries.firstOrNull { it.key == key }
  }
}

enum class DisplayStyle(val key: String) {
  CARDS("cards"), FOCUS("focus"), RINGS("rings"), DENSE("dense")
}

fun appIconThemeColor(key: String?): ThemeColor = when (key) {
  "teal" -> ThemeColor.PETROL
  "header", "yellow" -> ThemeColor.YELLOW
  null -> ThemeColor.PETROL
  else -> ThemeColor.fromKey(key) ?: ThemeColor.PETROL
}

enum class WidgetBackground(val key: String) {
  SOLID("solid"), SEE_THROUGH("seeThrough"), TRANSPARENT("transparent");

  companion object {
    fun fromKey(key: String): WidgetBackground? = entries.firstOrNull { it.key == key }
  }
}

fun openCodePlanBadgeText(plan: String): String? = when (plan) {
  "go" -> "Go"
  "goPlus" -> "Go Plus"
  "goTeams" -> "Go Teams"
  else -> null
}

data class Money(val amount: BigDecimal, val currency: String)

sealed interface WindowValue {
  data class MoneyAmount(
    val used: BigDecimal,
    val cap: BigDecimal? = null,
    val remaining: BigDecimal? = null,
    val currency: String = "USD"
  ) : WindowValue

  data class Percent(val points: Double) : WindowValue
  data class Credits(val money: Money) : WindowValue
}

data class UsageWindow(
  val id: WindowId,
  val value: WindowValue,
  val resetAt: Instant? = null,
  val isLimited: Boolean = false
) {
  val fraction: Double?
    get() = when (value) {
      is WindowValue.MoneyAmount -> {
        val cap = value.cap
        if (cap == null || cap <= BigDecimal.ZERO) null else value.used.toDouble() / cap.toDouble()
      }
      is WindowValue.Percent -> value.points / 100.0
      is WindowValue.Credits -> null
    }

  val barFraction: Double?
    get() = fraction?.takeIf { it.isFinite() }?.coerceIn(0.0, 1.0)

  val level: UsageLevel
    get() {
      val f = fraction
      return when {
        isLimited || (f != null && f >= 0.999999) -> UsageLevel.REACHED
        f != null && f >= 0.9 -> UsageLevel.WARNING
        else -> UsageLevel.NORMAL
      }
    }

  val isBalanceOnly: Boolean get() = value is WindowValue.Credits
}

data class PrepaidBalanceBreakdown(val granted: Money, val toppedUp: Money)

data class MoatStatus(
  val interval: String? = null,
  val currentPeriodEnd: Instant? = null,
  val cancelAtPeriodEnd: Boolean = false,
  val savings: Money? = null
)

data class SpendLimit(
  val scope: String? = null,
  val modelLabel: String? = null,
  val limit: Money,
  val spent: Money,
  val isLimited: Boolean = false,
  val resetAt: Instant? = null,
  val resetInterval: String? = null
)

data class ProviderDetails(
  val purchasedCredits: Money? = null,
  val freeCredits: Money? = null,
  val belowThreshold: Boolean = false,
  val creditThreshold: Money? = null,
  val moat: MoatStatus? = null,
  val spendLimits: List<SpendLimit> = emptyList(),
  val accountOrgID: String? = null,
  val balanceUnavailable: Boolean = false,
  val balanceBreakdowns: List<PrepaidBalanceBreakdown> = emptyList()
) {
  val extraCredits: Money?
    get() {
      if (purchasedCredits == null && freeCredits == null) return null
      val sum = (purchasedCredits?.amount ?: BigDecimal.ZERO) + (freeCredits?.amount ?: BigDecimal.ZERO)
      return Money(sum, "USD")
    }
}

data class ProviderSnapshot(
  val provider: ProviderId,
  val planName: String? = null,
  val accountName: String? = null,
  val windows: List<UsageWindow>,
  val updatedAt: Instant,
  val details: ProviderDetails? = null
) {
  val focusWindow: UsageWindow?
    get() = windows.maxWithOrNull(
      compareBy<UsageWindow> {
        when (it.level) {
          UsageLevel.NORMAL -> 0
          UsageLevel.WARNING -> 1
          UsageLevel.REACHED -> 2
        }
      }.thenBy { it.fraction ?: -Double.MAX_VALUE }
    )

  fun normalizedAt(now: Instant): ProviderSnapshot {
    val updated = windows.map { window ->
      val resetAt = window.resetAt
      if (resetAt == null || resetAt.isAfter(now)) {
        window
      } else {
        when (val value = window.value) {
          is WindowValue.MoneyAmount -> window.copy(
            value = value.copy(used = BigDecimal.ZERO, remaining = value.cap ?: value.remaining),
            resetAt = null,
            isLimited = false
          )
          is WindowValue.Percent -> window.copy(
            value = WindowValue.Percent(0.0),
            resetAt = null,
            isLimited = false
          )
          is WindowValue.Credits -> window
        }
      }
    }
    return copy(windows = updated)
  }
}

data class ProviderCredential(val apiKey: String, val orgID: String? = null)

enum class CardState { OK, STALE, MISSING_KEY, ERROR }

data class UsageForecast(
  val projectedLimitAt: Instant,
  val secondsToLimit: Long
)

object UsageForecastCalculator {
  fun forecasts(
    current: ProviderSnapshot,
    previous: ProviderSnapshot?
  ): Map<WindowId, UsageForecast> {
    if (previous == null || previous.provider != current.provider) return emptyMap()
    val elapsedMillis = current.updatedAt.toEpochMilli() - previous.updatedAt.toEpochMilli()
    if (elapsedMillis <= 0) return emptyMap()
    val elapsedSeconds = elapsedMillis / 1000.0
    return current.windows.mapNotNull { window ->
      val old = previous.windows.firstOrNull { it.id == window.id } ?: return@mapNotNull null
      forecast(window, old, elapsedSeconds, current.updatedAt)?.let { window.id to it }
    }.toMap()
  }

  private fun forecast(
    current: UsageWindow,
    previous: UsageWindow,
    elapsedSeconds: Double,
    now: Instant
  ): UsageForecast? {
    val resetAt = current.resetAt ?: return null
    if (current.isLimited || !resetAt.isAfter(now) || previous.resetAt != resetAt) return null

    val (delta, remaining) = when {
      previous.value is WindowValue.MoneyAmount && current.value is WindowValue.MoneyAmount -> {
        val cap = current.value.cap ?: return null
        if (cap <= BigDecimal.ZERO) return null
        val d = (current.value.used - previous.value.used).toDouble()
        val r = (cap - current.value.used).toDouble()
        d to r
      }
      previous.value is WindowValue.Percent && current.value is WindowValue.Percent -> {
        (current.value.points - previous.value.points) to (100.0 - current.value.points)
      }
      else -> return null
    }

    if (!delta.isFinite() || delta <= 0.0 || !remaining.isFinite() || remaining <= 0.0) return null
    val seconds = (elapsedSeconds * remaining / delta).toLong()
    if (seconds <= 0) return null
    val projected = now.plusSeconds(seconds)
    if (!projected.isBefore(resetAt)) return null
    return UsageForecast(projectedLimitAt = projected, secondsToLimit = seconds)
  }
}

data class UsageSummary(
  val limitsReached: Int,
  val providersNotRefreshing: Int
) {
  val statusKey: String
    get() = when {
      limitsReached > 0 && providersNotRefreshing > 0 -> "status.both"
      limitsReached > 0 -> "status.limitReached"
      providersNotRefreshing > 0 -> "status.providerIssue"
      else -> "status.allClear"
    }

  val statusArgs: Array<Any>
    get() = when {
      limitsReached > 0 && providersNotRefreshing > 0 -> arrayOf(limitsReached.toString(), providersNotRefreshing.toString())
      limitsReached > 0 -> arrayOf(limitsReached.toString())
      providersNotRefreshing > 0 -> arrayOf(providersNotRefreshing.toString())
      else -> emptyArray()
    }

  companion object {
    fun from(cards: Collection<ProviderCardState>): UsageSummary {
      var limitsReached = 0
      var providersNotRefreshing = 0
      for (card in cards) {
        limitsReached += card.snapshot?.windows?.count { it.level == UsageLevel.REACHED } ?: 0
        when (card.state) {
          CardState.STALE, CardState.ERROR, CardState.MISSING_KEY -> providersNotRefreshing += 1
          CardState.OK -> Unit
        }
      }
      return UsageSummary(limitsReached = limitsReached, providersNotRefreshing = providersNotRefreshing)
    }
  }
}

data class ProviderCardState(
  val provider: ProviderId,
  val snapshot: ProviderSnapshot? = null,
  val state: CardState = CardState.OK,
  val errorKey: String? = null,
  val staleAt: Instant? = null,
  val forecasts: Map<WindowId, UsageForecast> = emptyMap()
)
