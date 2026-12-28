package dev.mojoaar.nenpi.widget

import androidx.compose.ui.graphics.Color
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.SpendLimit
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WidgetBackground
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.domain.WindowValue
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.ui.formatPercent
import dev.mojoaar.nenpi.ui.spendLimitValueText
import org.junit.Assert.assertEquals
import org.junit.Test
import java.math.BigDecimal

class WidgetFormattingTest {
    @Test fun formatPercentFloorsUsageAndFormatsDouble() {
        assertEquals("0%", formatPercent(-0.2))
        assertEquals("-", formatPercent(Double.NaN))
        assertEquals("0%", formatPercent(0.0))
        assertEquals("50%", formatPercent(50.0))
        assertEquals("89%", formatPercent(89.9))
        assertEquals("90%", formatPercent(90.0))
        assertEquals("99%", formatPercent(99.6))
        assertEquals("100%", formatPercent(100.0))
        assertEquals("150%", formatPercent(150.9))
    }

    @Test fun spendLimitValueTextUsesFloatingPointPercentForIntegerAmounts() {
        val loc = Localization(mapOf("window.of" to "%1\$s / %2\$s"), "en")
        val half = SpendLimit(limit = Money(BigDecimal("10"), "USD"), spent = Money(BigDecimal("5"), "USD"))
        val ninety = SpendLimit(limit = Money(BigDecimal("10"), "USD"), spent = Money(BigDecimal("9"), "USD"))
        assertEquals("50%", spendLimitValueText(half, loc, showDollars = false))
        assertEquals("90%", spendLimitValueText(ninety, loc, showDollars = false))
    }

    @Test fun statusThresholdsAlignWithDisplayedPercent() {
        assertEquals(UsageLevel.NORMAL, UsageWindow(WindowId.WEEKLY, WindowValue.Percent(89.9), null, false).level)
        assertEquals(UsageLevel.WARNING, UsageWindow(WindowId.WEEKLY, WindowValue.Percent(90.0), null, false).level)
        assertEquals(UsageLevel.WARNING, UsageWindow(WindowId.WEEKLY, WindowValue.Percent(99.9), null, false).level)
        assertEquals(UsageLevel.REACHED, UsageWindow(WindowId.WEEKLY, WindowValue.Percent(100.0), null, false).level)
    }

    @Test fun widgetBackgroundColorUsesTranslucentScrimWhenSeeThrough() {
        val base = Color(0xFF1A0F2E)
        assertEquals(1f, widgetBackgroundColor(base, WidgetBackground.SOLID).alpha, 0.001f)
        assertEquals(0.62f, widgetBackgroundColor(base, WidgetBackground.SEE_THROUGH).alpha, 0.001f)
    }

    @Test fun widgetBackgroundColorIsTransparentForNoBackground() {
        val base = Color(0xFF1A0F2E)
        val transparent = WidgetBackground.fromKey("transparent")
        assertEquals(0f, widgetBackgroundColor(base, transparent!!).alpha, 0.001f)
    }

    @Test fun widgetProgressFractionClampsAndSkipsBalanceOnly() {
        val window = UsageWindow(WindowId.WEEKLY, WindowValue.Percent(95.0), null, false)
        assertEquals(0.95f, widgetProgressFraction(window) ?: 0f, 0.001f)
        val over = UsageWindow(WindowId.WEEKLY, WindowValue.Percent(150.0), null, false)
        assertEquals(1f, widgetProgressFraction(over) ?: 0f, 0.001f)
        val under = UsageWindow(WindowId.WEEKLY, WindowValue.Percent(-10.0), null, false)
        assertEquals(0f, widgetProgressFraction(under) ?: 1f, 0.001f)
        val credits = UsageWindow(
            WindowId.BALANCE_USD,
            WindowValue.Credits(Money(BigDecimal("12"), "USD")),
            null,
            false
        )
        assertEquals(null, widgetProgressFraction(credits))
        assertEquals(null, widgetProgressFraction(null))
    }
}
