package dev.mojoaar.nenpi.domain

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

class RateAndModelTest {
    private fun utc(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0): Instant =
        java.time.LocalDateTime.of(year, month, day, hour, minute).toInstant(ZoneOffset.UTC)

    @Test fun deepSeekScheduleUsesUtcWeekdayWindows() {
        assertEquals(DeepSeekTier.OFF_PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 0, 59)))
        assertEquals(DeepSeekTier.PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 1)))
        assertEquals(DeepSeekTier.PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 3, 59)))
        assertEquals(DeepSeekTier.OFF_PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 4)))
        assertEquals(DeepSeekTier.OFF_PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 5, 59)))
        assertEquals(DeepSeekTier.PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 6)))
        assertEquals(DeepSeekTier.PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 9, 59)))
        assertEquals(DeepSeekTier.OFF_PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 21, 10)))
        assertEquals(DeepSeekTier.OFF_PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 26, 1)))
        assertEquals(DeepSeekTier.OFF_PEAK, DeepSeekRateSchedule.tier(utc(2026, 12, 27, 6)))
    }

    @Test fun appIconAndWidgetBackgroundSettingsParse() {
        assertEquals(ThemeColor.PETROL, appIconThemeColor("teal"))
        assertEquals(ThemeColor.YELLOW, appIconThemeColor("header"))
        assertEquals(ThemeColor.PETROL, appIconThemeColor("petrol"))
        assertEquals(ThemeColor.PURPLE, appIconThemeColor("purple"))
        assertEquals(ThemeColor.YELLOW, appIconThemeColor("yellow"))
        assertEquals(ThemeColor.BLUE, appIconThemeColor("blue"))
        assertEquals(ThemeColor.RED, appIconThemeColor("red"))
        assertEquals(ThemeColor.BLACK, appIconThemeColor("black"))
        assertEquals(ThemeColor.PETROL, appIconThemeColor("unknown"))
        assertEquals(ThemeColor.PETROL, appIconThemeColor(null))
        assertEquals(WidgetBackground.SOLID, WidgetBackground.fromKey("solid"))
        assertEquals(WidgetBackground.SEE_THROUGH, WidgetBackground.fromKey("seeThrough"))
        assertEquals(WidgetBackground.TRANSPARENT, WidgetBackground.fromKey("transparent"))
        assertEquals(null, WidgetBackground.fromKey("unknown"))
    }

    @Test fun openCodePlanBadgeMapsSelection() {
        assertEquals(null, openCodePlanBadgeText("auto"))
        assertEquals("Go", openCodePlanBadgeText("go"))
        assertEquals("Go Plus", openCodePlanBadgeText("goPlus"))
        assertEquals("Go Teams", openCodePlanBadgeText("goTeams"))
        assertEquals(null, openCodePlanBadgeText("unknown"))
    }

    @Test fun nextTransitionJumpsAcrossOffPeakAndWeekend() {
        assertEquals(utc(2026, 12, 21, 4), DeepSeekRateSchedule.nextTransition(utc(2026, 12, 21, 1)))
        assertEquals(utc(2026, 12, 21, 6), DeepSeekRateSchedule.nextTransition(utc(2026, 12, 21, 4)))
        assertEquals(utc(2026, 12, 21, 10), DeepSeekRateSchedule.nextTransition(utc(2026, 12, 21, 9)))
        // 2026-12-25 is Friday.
        assertEquals(utc(2026, 12, 28, 1), DeepSeekRateSchedule.nextTransition(utc(2026, 12, 25, 10)))
        assertEquals(utc(2026, 12, 28, 1), DeepSeekRateSchedule.nextTransition(utc(2026, 12, 27, 15)))
    }
}
