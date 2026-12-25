package dev.mojoaar.nenpi.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import dev.mojoaar.nenpi.domain.ThemeMode

data class NenpiColors(
    val background: Color,
    val surface: Color,
    val elevated: Color,
    val text: Color,
    val muted: Color,
    val faint: Color,
    val outline: Color,
    val accentStart: Color,
    val accentMid: Color,
    val accentEnd: Color,
    val blue: Color,
    val green: Color,
    val orange: Color,
    val red: Color
)

private val DarkColors = NenpiColors(
    background = Color(0xFF081E28),
    surface = Color(0xFF0F3645),
    elevated = Color(0xFF132631),
    text = Color(0xFFF1F7FA),
    muted = Color(0xFF9DB6C2),
    faint = Color(0xFF7792A0),
    outline = Color(0x33FFFFFF),
    accentStart = Color(0xFFFFE9A8),
    accentMid = Color(0xFFFFB02E),
    accentEnd = Color(0xFFFF6A00),
    blue = Color(0xFF0A84FF),
    green = Color(0xFF34C759),
    orange = Color(0xFFFF9F0A),
    red = Color(0xFFFF453A)
)

private val LightColors = NenpiColors(
    background = Color(0xFFEEF5F7),
    surface = Color(0xFFFFFFFF),
    elevated = Color(0xFFF7FBFC),
    text = Color(0xFF0B2530),
    muted = Color(0xFF45606D),
    faint = Color(0xFF68808C),
    outline = Color(0xFFCFDFE5),
    accentStart = Color(0xFFFFE9A8),
    accentMid = Color(0xFFFFB02E),
    accentEnd = Color(0xFFFF6A00),
    blue = Color(0xFF0A84FF),
    green = Color(0xFF34C759),
    orange = Color(0xFFFF9F0A),
    red = Color(0xFFFF453A)
)

val LocalNenpi = staticCompositionLocalOf { DarkColors }

@Composable
fun NenpiTheme(mode: ThemeMode, content: @Composable () -> Unit) {
    val dark = when (mode) {
        ThemeMode.AUTO -> isSystemInDarkTheme()
        ThemeMode.LIGHT -> false
        ThemeMode.DARK -> true
    }
    val c = if (dark) DarkColors else LightColors
    val scheme = if (dark) {
        darkColorScheme(
            primary = c.accentMid,
            secondary = c.blue,
            background = c.background,
            surface = c.surface,
            onPrimary = Color(0xFF081E28),
            onSecondary = Color.White,
            onBackground = c.text,
            onSurface = c.text,
            surfaceVariant = c.elevated,
            onSurfaceVariant = c.muted,
            outline = c.outline,
            error = c.red
        )
    } else {
        lightColorScheme(
            primary = c.accentEnd,
            secondary = c.blue,
            background = c.background,
            surface = c.surface,
            onPrimary = Color.White,
            onSecondary = Color.White,
            onBackground = c.text,
            onSurface = c.text,
            surfaceVariant = c.elevated,
            onSurfaceVariant = c.muted,
            outline = c.outline,
            error = c.red
        )
    }
    MaterialTheme(colorScheme = scheme) {
        CompositionLocalProvider(LocalNenpi provides c, content = content)
    }
}
