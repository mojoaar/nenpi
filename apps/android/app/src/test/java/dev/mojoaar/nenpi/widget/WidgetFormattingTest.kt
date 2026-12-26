package dev.mojoaar.nenpi.widget

import androidx.compose.ui.graphics.Color
import dev.mojoaar.nenpi.domain.WidgetBackground
import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetFormattingTest {
    @Test fun formatPercentRoundsAndFormatsDouble() {
        assertEquals("0%", formatPercent(0.0))
        assertEquals("50%", formatPercent(50.0))
        assertEquals("100%", formatPercent(99.6))
    }

    @Test fun widgetBackgroundColorUsesTranslucentScrimWhenSeeThrough() {
        val base = Color(0xFF1A0F2E)
        assertEquals(1f, widgetBackgroundColor(base, WidgetBackground.SOLID).alpha, 0.001f)
        assertEquals(0.62f, widgetBackgroundColor(base, WidgetBackground.SEE_THROUGH).alpha, 0.001f)
    }
}
