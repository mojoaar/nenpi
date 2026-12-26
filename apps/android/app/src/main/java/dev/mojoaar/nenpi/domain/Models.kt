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

enum class AppIconVariant(val key: String) {
  TEAL("teal"), YELLOW("yellow");

  companion object {
    fun fromKey(key: String): AppIconVariant? = when (key) {
      "teal" -> TEAL
      "yellow", "header" -> YELLOW
      else -> null
    }
  }
}

enum class WidgetBackground(val key: String) {
  SOLID("solid"), SEE_THROUGH("seeThrough");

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
}

data class ProviderCredential(val apiKey: String, val orgID: String? = null)

enum class CardState { OK, STALE, MISSING_KEY, ERROR }

data class ProviderCardState(
  val provider: ProviderId,
  val snapshot: ProviderSnapshot? = null,
  val state: CardState = CardState.OK,
  val errorKey: String? = null,
  val staleAt: Instant? = null
)
