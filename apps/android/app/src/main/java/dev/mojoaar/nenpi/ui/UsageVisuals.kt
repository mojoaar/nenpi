package dev.mojoaar.nenpi.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.mojoaar.nenpi.domain.UsageForecast
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import java.time.Instant

@Composable
internal fun RingGaugeOrCoin(window: UsageWindow, showDollars: Boolean) {
    val value = ringValueText(window, showDollars)
    if (window.isBalanceOnly) {
        Coin(value)
    } else {
        Ring(fraction = window.barFraction ?: 0.0, color = levelColor(window.level), value = value)
    }
}

@Composable
internal fun WindowRing(
    window: UsageWindow,
    loc: Localization,
    now: Instant,
    showDollars: Boolean,
    showCountdown: Boolean,
    forecast: UsageForecast?
) {
    val colors = LocalNenpi.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        RingGaugeOrCoin(window, showDollars)
        Text(loc.t(window.id.labelKey), fontSize = 11.sp, fontWeight = FontWeight.Medium, color = colors.muted)
        val detail = footerText(window, loc, now, showDollars, showCountdown, forecast)
        if (detail.isNotBlank()) Text(detail, fontSize = 9.sp, color = colors.muted, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
internal fun Coin(text: String, size: Dp = 58.dp) {
    val colors = LocalNenpi.current
    Box(
        Modifier
            .size(size)
            .clip(CircleShape)
            .background(colors.blue),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text,
            fontSize = 10.sp,
            fontWeight = FontWeight.SemiBold,
            color = Color.White,
            maxLines = 1
        )
    }
}

@Composable
internal fun Ring(fraction: Double, color: Color, value: String, diameter: Dp = 58.dp, line: Dp = 5.dp) {
    val colors = LocalNenpi.current
    Box(modifier = Modifier.size(diameter), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val stroke = line.toPx()
            val inset = stroke / 2f
            val arcSize = Size(size.width - stroke, size.height - stroke)
            drawArc(
                color = colors.elevated,
                startAngle = -90f,
                sweepAngle = 360f,
                useCenter = false,
                topLeft = Offset(inset, inset),
                size = arcSize,
                style = Stroke(width = stroke, cap = StrokeCap.Round)
            )
            if (fraction > 0.0) {
                drawArc(
                    color = color,
                    startAngle = -90f,
                    sweepAngle = (360.0 * fraction.coerceIn(0.0, 1.0)).toFloat(),
                    useCenter = false,
                    topLeft = Offset(inset, inset),
                    size = arcSize,
                    style = Stroke(width = stroke, cap = StrokeCap.Round)
                )
            }
        }
        Text(
            value,
            fontSize = (diameter.value * 0.20f).sp,
            fontWeight = FontWeight.Bold,
            color = colors.text,
            fontFamily = FontFamily.Monospace,
            maxLines = 1
        )
    }
}

@Composable
internal fun WindowRow(
    window: UsageWindow,
    loc: Localization,
    now: Instant,
    showDollars: Boolean,
    showCountdown: Boolean,
    forecast: UsageForecast?
) {
    val colors = LocalNenpi.current
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(loc.t(window.id.labelKey), fontSize = 12.sp, color = colors.muted, modifier = Modifier.weight(1f))
            Text(
                windowValueText(window, loc, showDollars),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = colors.text,
                fontFamily = FontFamily.Monospace,
                maxLines = 1
            )
        }
        if (!window.isBalanceOnly) {
            val fraction = window.barFraction
            if (fraction != null) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(5.dp)
                        .clip(CircleShape)
                        .background(colors.elevated)
                ) {
                    Box(
                        Modifier
                            .fillMaxWidth(fraction.toFloat().coerceIn(0f, 1f))
                            .height(5.dp)
                            .clip(CircleShape)
                            .background(levelColor(window.level))
                    )
                }
            }
        }
        val footer = footerText(window, loc, now, showDollars, showCountdown, forecast)
        if (footer.isNotBlank()) {
            Text(footer, fontSize = 10.sp, color = footerColor(window.level))
        }
    }
}

@Composable
internal fun DenseWindowRow(
    window: UsageWindow,
    loc: Localization,
    now: Instant,
    showDollars: Boolean,
    showCountdown: Boolean,
    forecast: UsageForecast?
) {
    val colors = LocalNenpi.current
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(loc.t(window.id.labelKey), fontSize = 11.sp, color = colors.muted, modifier = Modifier.width(72.dp))
            if (!window.isBalanceOnly) {
                val fraction = window.barFraction
                if (fraction != null) {
                    Box(
                        Modifier
                            .weight(1f)
                            .height(4.dp)
                            .clip(CircleShape)
                            .background(colors.elevated)
                    ) {
                        Box(
                            Modifier
                                .fillMaxWidth(fraction.toFloat().coerceIn(0f, 1f))
                                .height(4.dp)
                                .clip(CircleShape)
                                .background(levelColor(window.level))
                        )
                    }
                    Spacer(Modifier.width(8.dp))
                } else {
                    Spacer(Modifier.weight(1f))
                }
            } else {
                Spacer(Modifier.weight(1f))
            }
            Text(
                windowValueText(window, loc, showDollars),
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                color = colors.text,
                fontFamily = FontFamily.Monospace
            )
        }
        val footer = footerText(window, loc, now, showDollars, showCountdown, forecast)
        if (footer.isNotBlank()) Text(footer, fontSize = 9.sp, color = footerColor(window.level))
    }
}

@Composable
internal fun levelColor(level: UsageLevel): Color {
    val colors = LocalNenpi.current
    return when (level) {
        UsageLevel.REACHED -> colors.red
        UsageLevel.WARNING -> colors.orange
        UsageLevel.NORMAL -> colors.green
    }
}

@Composable
internal fun footerColor(level: UsageLevel): Color {
    val colors = LocalNenpi.current
    return when (level) {
        UsageLevel.REACHED -> colors.red
        UsageLevel.WARNING -> colors.orange
        UsageLevel.NORMAL -> colors.muted
    }
}

@Composable
internal fun PlanPill(text: String, isMoat: Boolean = false) {
    val colors = LocalNenpi.current
    val tint = if (isMoat) colors.orange else colors.accentStart
    Box(
        Modifier
            .padding(start = 8.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(tint.copy(alpha = 0.18f))
            .padding(horizontal = 7.dp, vertical = 2.dp)
    ) {
        Text(text.uppercase(), fontSize = 9.sp, fontWeight = FontWeight.SemiBold, color = tint, letterSpacing = 0.4.sp)
    }
}
