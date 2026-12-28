package dev.mojoaar.nenpi.ui

import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.SpendLimit
import dev.mojoaar.nenpi.domain.UsageForecast
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowValue
import dev.mojoaar.nenpi.domain.openCodePlanBadgeText
import java.math.BigDecimal
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Currency
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.floor

internal fun formatMoney(money: Money): String {
    return try {
        val formatter = NumberFormat.getCurrencyInstance(Locale.US)
        formatter.currency = Currency.getInstance(money.currency)
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.format(money.amount)
    } catch (_: Exception) {
        "${money.amount} ${money.currency}"
    }
}

internal fun formatPercent(points: Double): String {
    if (!points.isFinite()) return "-"
    return String.format(Locale.US, "%.0f%%", maxOf(0.0, floor(points)))
}

internal fun spendLimitValueText(limit: SpendLimit, loc: Localization, showDollars: Boolean): String {
    val cap = limit.limit.amount
    return if (!showDollars && cap > BigDecimal.ZERO) {
        val percent = (limit.spent.amount.toDouble() / cap.toDouble()) * 100.0
        formatPercent(percent)
    } else {
        loc.t("window.of", formatMoney(limit.spent), formatMoney(limit.limit))
    }
}

internal fun formatTime(instant: Instant): String =
    DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.systemDefault()).format(instant)

internal fun formatDate(instant: Instant): String =
    DateTimeFormatter.ofPattern("yyyy-MM-dd").withZone(ZoneId.systemDefault()).format(instant)

internal fun formatResetTime(reset: Instant, now: Instant, zone: ZoneId = ZoneId.systemDefault()): String {
    val resetZoned = reset.atZone(zone)
    val sameDay = resetZoned.toLocalDate() == now.atZone(zone).toLocalDate()
    val pattern = if (sameDay) "HH:mm" else "yyyy-MM-dd HH:mm"
    return DateTimeFormatter.ofPattern(pattern).format(resetZoned)
}

internal fun durationText(seconds: Long, loc: Localization): String {
    val totalMinutes = maxOf(1, ceil(seconds / 60.0).toLong())
    val days = totalMinutes / 1440
    val hours = (totalMinutes % 1440) / 60
    val minutes = totalMinutes % 60
    return when {
        days > 0 -> loc.t("duration.daysHours", days.toString(), hours.toString())
        hours > 0 -> loc.t("duration.hoursMinutes", hours.toString(), minutes.toString())
        else -> loc.t("duration.minutes", minutes.toString())
    }
}

internal fun providerPlanName(snapshot: ProviderSnapshot, settings: AppSettings): String? {
    return if (snapshot.provider == ProviderId.OPEN_CODE_GO) {
        openCodePlanBadgeText(settings.openCodePlan) ?: snapshot.planName
    } else {
        snapshot.planName
    }
}

internal fun windowValueText(window: UsageWindow, loc: Localization, showDollars: Boolean): String {
    return when (val value = window.value) {
        is WindowValue.MoneyAmount -> {
            if (!showDollars) {
                val fraction = window.fraction
                if (fraction != null && fraction.isFinite()) formatPercent(fraction * 100.0) else "-"
            } else {
                val used = formatMoney(Money(value.used, value.currency))
                val cap = value.cap?.let { formatMoney(Money(it, value.currency)) }
                if (cap != null) loc.t("window.of", used, cap) else used
            }
        }
        is WindowValue.Percent -> formatPercent(value.points)
        is WindowValue.Credits -> if (showDollars) loc.t("window.left", formatMoney(value.money)) else "-"
    }
}

internal fun ringValueText(window: UsageWindow, showDollars: Boolean): String {
    return when (val value = window.value) {
        is WindowValue.Percent -> formatPercent(value.points)
        is WindowValue.Credits -> if (showDollars) formatMoney(value.money) else "-"
        is WindowValue.MoneyAmount -> {
            val fraction = window.fraction
            when {
                fraction != null && fraction.isFinite() -> formatPercent(fraction * 100.0)
                showDollars -> formatMoney(Money(value.used, value.currency))
                else -> "-"
            }
        }
    }
}

internal fun footerText(
    window: UsageWindow,
    loc: Localization,
    now: Instant,
    showDollars: Boolean,
    showCountdown: Boolean,
    forecast: UsageForecast? = null
): String {
    val pieces = mutableListOf<String>()
    when (window.level) {
        UsageLevel.REACHED -> pieces += loc.t("window.limitReached")
        UsageLevel.WARNING -> pieces += loc.t("window.almostAtLimit")
        UsageLevel.NORMAL -> Unit
    }
    if (showDollars && window.value is WindowValue.MoneyAmount) {
        val value = window.value
        val remaining = value.remaining
        if (remaining != null) pieces += loc.t("window.left", formatMoney(Money(remaining, value.currency)))
    }
    window.resetAt?.let { reset ->
        val base = loc.t("window.reset", formatResetTime(reset, now))
        if (showCountdown && reset.isAfter(now)) {
            pieces += "$base (${loc.t("window.resetIn", durationText(reset.epochSecond - now.epochSecond, loc))})"
        } else {
            pieces += base
        }
    }
    if (showCountdown && forecast != null) {
        pieces += loc.t("window.forecast", durationText(forecast.secondsToLimit, loc))
    }
    return pieces.joinToString(" · ")
}
