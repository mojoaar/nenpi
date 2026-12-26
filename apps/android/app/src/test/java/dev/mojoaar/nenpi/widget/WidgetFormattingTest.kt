package dev.mojoaar.nenpi.widget

import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetFormattingTest {
    @Test fun formatPercentRoundsAndFormatsDouble() {
        assertEquals("0%", formatPercent(0.0))
        assertEquals("50%", formatPercent(50.0))
        assertEquals("100%", formatPercent(99.6))
    }
}
