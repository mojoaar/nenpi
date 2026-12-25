package dev.mojoaar.nenpi.localization

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

class LocalizationTest {
    @Test fun resolvesSupportedLanguageAndFallsBackToEnglish() {
        assertEquals("nb", Localization.resolveCode("system", listOf(Locale("nb", "NO"))))
        assertEquals("da", Localization.resolveCode("da", listOf(Locale.US)))
        assertEquals("en", Localization.resolveCode("system", listOf(Locale.JAPANESE)))
        assertEquals("sv", Localization.resolveCode("bogus", listOf(Locale("sv", "SE"))))
    }

    @Test fun formatsPlaceholdersAndKeepsMissingKey() {
        val loc = Localization.fromTable(mapOf("window.of" to "{0} of {1}", "duration.minutes" to "{0} min"), "en")
        assertEquals("$4.19 of $14.00", loc.t("window.of", "$4.19", "$14.00"))
        assertEquals("42 min", loc.t("duration.minutes", "42"))
        assertEquals("missing.key", loc.t("missing.key"))
    }
}
