package dev.mojoaar.nenpi.widget

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.action.actionStartActivity
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.action.clickable
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.Dp
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.layout.Box
import androidx.glance.layout.RowScope
import androidx.glance.layout.size
import dev.mojoaar.nenpi.MainActivity
import dev.mojoaar.nenpi.NenpiApplication
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.domain.CardState
import dev.mojoaar.nenpi.domain.DisplayStyle
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowValue
import dev.mojoaar.nenpi.domain.WidgetBackground
import dev.mojoaar.nenpi.domain.openCodePlanBadgeText
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.ui.theme.NenpiColors
import dev.mojoaar.nenpi.ui.theme.themePalette
import kotlinx.coroutines.flow.first
import java.math.BigDecimal
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

data class WidgetData(
    val localization: Localization,
    val settings: AppSettings,
    val cards: List<ProviderCardState>,
    val colors: NenpiColors
)

private suspend fun loadWidgetData(context: Context): WidgetData {
    val app = context.applicationContext as NenpiApplication
    val settings = app.graph.settings.settings.first()
    val localization = Localization.load(context, settings.language)
    val cached = app.graph.usage.cachedSnapshots()
    val cards = ProviderId.ordered
        .filter { it in settings.enabledProviders }
        .map { id ->
            val snapshot = cached[id]
            ProviderCardState(
                provider = id,
                snapshot = snapshot,
                state = if (snapshot == null) CardState.MISSING_KEY else CardState.OK,
                errorKey = if (snapshot == null) "state.missingKey" else null
            )
        }
    val systemDark = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    val colors = themePalette(settings.themeMode, settings.themeColor, systemDark)
    return WidgetData(localization, settings, cards, colors)
}

abstract class NenpiBaseWidget(private val style: DisplayStyle) : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val data = loadWidgetData(context)
        provideContent { NenpiWidgetContent(data, style) }
    }
}

class NenpiCardsWidget : NenpiBaseWidget(DisplayStyle.CARDS)
class NenpiFocusWidget : NenpiBaseWidget(DisplayStyle.FOCUS)
class NenpiRingsWidget : NenpiBaseWidget(DisplayStyle.RINGS)
class NenpiDenseWidget : NenpiBaseWidget(DisplayStyle.DENSE)

class CardsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NenpiCardsWidget()
}
class FocusWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NenpiFocusWidget()
}
class RingsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NenpiRingsWidget()
}
class DenseWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NenpiDenseWidget()
}

suspend fun updateGlanceWidgets(context: Context) {
    val manager = GlanceAppWidgetManager(context)
    val widgets = listOf(NenpiCardsWidget(), NenpiFocusWidget(), NenpiRingsWidget(), NenpiDenseWidget())
    for (widget in widgets) {
        manager.getGlanceIds(widget::class.java).forEach { id ->
            widget.update(context, id)
        }
    }
}

internal fun widgetBackgroundColor(base: Color, background: WidgetBackground): Color {
    return if (background == WidgetBackground.SEE_THROUGH) base.copy(alpha = 0.62f) else base
}

@Composable
private fun NenpiWidgetContent(data: WidgetData, style: DisplayStyle) {
    val colors = data.colors
    val background = widgetBackgroundColor(colors.background, data.settings.widgetBackground)
    val accent = colors.accentMid

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ColorProvider(background))
            .padding(8.dp)
            .clickable(actionStartActivity<MainActivity>())
    ) {
        Text(
            text = "Nenpi",
            style = TextStyle(
                color = ColorProvider(accent),
                fontSize = 14.sp,
                fontWeight = FontWeight.Bold
            )
        )
        if (data.cards.isEmpty()) {
            Spacer(GlanceModifier.height(4.dp))
            Text(
                text = data.localization.t("widget.noProviders"),
                style = TextStyle(color = ColorProvider(colors.muted), fontSize = 12.sp)
            )
        } else {
            Spacer(GlanceModifier.height(2.dp))
            when (style) {
                DisplayStyle.CARDS -> data.cards.forEach { card ->
                    WidgetProviderBlock(card, data.localization, data.settings, colors, compact = false)
                }
                DisplayStyle.DENSE -> data.cards.forEach { card ->
                    WidgetProviderBlock(card, data.localization, data.settings, colors, compact = true)
                }
                DisplayStyle.FOCUS -> {
                    val focusCard = data.cards.maxByOrNull { urgency(it.snapshot) } ?: data.cards.first()
                    val others = data.cards.filter { it.provider != focusCard.provider }.take(2)
                    WidgetFocusBlock(focusCard, others, data.localization, data.settings, colors)
                }
                DisplayStyle.RINGS -> {
                    Row(modifier = GlanceModifier.fillMaxWidth()) {
                        data.cards.take(3).forEachIndexed { index, card ->
                            if (index > 0) Spacer(GlanceModifier.width(6.dp))
                            WidgetRingsBlock(card, data.localization, data.settings, colors)
                        }
                    }
                }
            }
        }
    }
}

internal fun widgetProgressFraction(window: UsageWindow?): Float? {
    if (window == null || window.isBalanceOnly) return null
    val fraction = window.fraction ?: return null
    if (!fraction.isFinite()) return null
    return fraction.coerceIn(0.0, 1.0).toFloat()
}

private fun levelColor(level: UsageLevel, colors: NenpiColors): Color = when (level) {
    UsageLevel.NORMAL -> colors.green
    UsageLevel.WARNING -> colors.orange
    UsageLevel.REACHED -> colors.red
}

private fun ringBitmap(
    fraction: Float?,
    color: Color,
    track: Color,
    size: Int = 144,
    stroke: Float = 15f
): Bitmap {
    val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = stroke
        strokeCap = Paint.Cap.ROUND
    }
    val inset = stroke / 2f + 4f
    val rect = RectF(inset, inset, size - inset, size - inset)
    paint.color = track.toArgb()
    canvas.drawOval(rect, paint)
    if (fraction != null) {
        paint.color = color.toArgb()
        canvas.drawArc(rect, -90f, 360f * fraction.coerceIn(0f, 1f), false, paint)
    }
    return bitmap
}

@Composable
private fun RingGauge(
    window: UsageWindow?,
    provider: ProviderId,
    localization: Localization,
    settings: AppSettings,
    colors: NenpiColors,
    size: Dp,
    ringColor: Color
) {
    val balance = window?.isBalanceOnly == true
    val fraction = if (balance) 1f else widgetProgressFraction(window)
    val color = if (balance) colors.accentMid else ringColor
    val bitmap = ringBitmap(fraction, color, colors.outline)
    val value = if (window != null) ringValueText(window, localization, settings, provider) else "-"
    val fontSize = when {
        size >= 64.dp && value.length <= 5 -> 16.sp
        value.length <= 5 -> 12.sp
        else -> 9.sp
    }
    Box(modifier = GlanceModifier.size(size), contentAlignment = Alignment.Center) {
        Image(
            provider = ImageProvider(bitmap),
            contentDescription = null,
            modifier = GlanceModifier.fillMaxSize()
        )
        Text(
            text = value,
            style = TextStyle(
                color = ColorProvider(colors.text),
                fontSize = fontSize,
                fontWeight = FontWeight.Bold
            )
        )
    }
}

private fun providerPlanName(card: ProviderCardState, settings: AppSettings): String? {
    return if (card.provider == ProviderId.OPEN_CODE_GO) {
        openCodePlanBadgeText(settings.openCodePlan) ?: card.snapshot?.planName
    } else {
        card.snapshot?.planName
    }
}

@Composable
private fun ProviderHeader(
    card: ProviderCardState,
    localization: Localization,
    settings: AppSettings,
    colors: NenpiColors
) {
    val level = card.snapshot?.focusWindow?.level ?: UsageLevel.NORMAL
    Row(verticalAlignment = Alignment.CenterVertically, modifier = GlanceModifier.fillMaxWidth()) {
        Text(
            text = "●",
            style = TextStyle(color = ColorProvider(levelColor(level, colors)), fontSize = 8.sp)
        )
        Spacer(GlanceModifier.width(4.dp))
        Text(
            text = localization.t(card.provider.labelKey),
            style = TextStyle(color = ColorProvider(colors.text), fontSize = 12.sp, fontWeight = FontWeight.Bold)
        )
        val plan = providerPlanName(card, settings)
        if (!plan.isNullOrBlank()) {
            Text(
                text = "  $plan",
                style = TextStyle(color = ColorProvider(colors.muted), fontSize = 10.sp)
            )
        }
    }
}

@Composable
private fun WidgetProviderBlock(
    card: ProviderCardState,
    localization: Localization,
    settings: AppSettings,
    colors: NenpiColors,
    compact: Boolean
) {
    Column(
        modifier = GlanceModifier
            .fillMaxWidth()
            .padding(horizontal = 2.dp, vertical = if (compact) 2.dp else 3.dp)
    ) {
        ProviderHeader(card, localization, settings, colors)
        val snapshot = card.snapshot
        if (snapshot == null) {
            Text(
                text = localization.t(card.errorKey ?: "state.missingKey"),
                style = TextStyle(color = ColorProvider(colors.muted), fontSize = 10.sp)
            )
        } else {
            val windows = if (compact) snapshot.windows.take(1) else snapshot.windows.take(2)
            windows.forEach { window ->
                val fraction = widgetProgressFraction(window)
                if (compact) {
                    Row(
                        modifier = GlanceModifier.fillMaxWidth().padding(top = 1.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = localization.t(window.id.labelKey),
                            style = TextStyle(color = ColorProvider(colors.muted), fontSize = 10.sp)
                        )
                        Spacer(GlanceModifier.width(6.dp))
                        if (fraction != null) {
                            LinearProgressIndicator(
                                progress = fraction,
                                modifier = GlanceModifier.defaultWeight().height(3.dp),
                                color = ColorProvider(levelColor(window.level, colors)),
                                backgroundColor = ColorProvider(colors.elevated)
                            )
                            Spacer(GlanceModifier.width(6.dp))
                        } else {
                            Spacer(GlanceModifier.defaultWeight())
                        }
                        Text(
                            text = widgetValueText(window, localization, settings, card.provider),
                            style = TextStyle(color = ColorProvider(colors.text), fontSize = 10.sp, fontWeight = FontWeight.Medium)
                        )
                    }
                } else {
                    Column(modifier = GlanceModifier.fillMaxWidth().padding(top = 1.dp)) {
                        Row(modifier = GlanceModifier.fillMaxWidth()) {
                            Text(
                                text = localization.t(window.id.labelKey),
                                style = TextStyle(color = ColorProvider(colors.muted), fontSize = 10.sp)
                            )
                            Spacer(GlanceModifier.width(6.dp))
                            Text(
                                text = widgetValueText(window, localization, settings, card.provider),
                                style = TextStyle(color = ColorProvider(colors.text), fontSize = 10.sp, fontWeight = FontWeight.Medium)
                            )
                        }
                        if (fraction != null) {
                            Spacer(GlanceModifier.height(1.dp))
                            LinearProgressIndicator(
                                progress = fraction,
                                modifier = GlanceModifier.fillMaxWidth().height(3.dp),
                                color = ColorProvider(levelColor(window.level, colors)),
                                backgroundColor = ColorProvider(colors.elevated)
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WidgetFocusBlock(
    card: ProviderCardState,
    others: List<ProviderCardState>,
    localization: Localization,
    settings: AppSettings,
    colors: NenpiColors
) {
    Column(modifier = GlanceModifier.fillMaxWidth().padding(6.dp)) {
        ProviderHeader(card, localization, settings, colors)
        val snapshot = card.snapshot
        if (snapshot == null) {
            Text(
                text = localization.t(card.errorKey ?: "state.missingKey"),
                style = TextStyle(color = ColorProvider(colors.muted), fontSize = 11.sp)
            )
        } else {
            val focus = snapshot.focusWindow
            if (focus != null) {
                Row(
                    modifier = GlanceModifier.padding(top = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    RingGauge(
                        window = focus,
                        provider = card.provider,
                        localization = localization,
                        settings = settings,
                        colors = colors,
                        size = 62.dp,
                        ringColor = levelColor(focus.level, colors)
                    )
                    Spacer(GlanceModifier.width(8.dp))
                    Column {
                        Text(
                            text = localization.t(focus.id.labelKey),
                            style = TextStyle(color = ColorProvider(colors.accentMid), fontSize = 11.sp)
                        )
                        Text(
                            text = widgetValueText(focus, localization, settings, card.provider),
                            style = TextStyle(color = ColorProvider(colors.text), fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        )
                    }
                }
            }
        }
        others.forEach { other ->
            val focus = other.snapshot?.focusWindow
            val fraction = widgetProgressFraction(focus)
            Row(
                modifier = GlanceModifier.fillMaxWidth().padding(top = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                val level = focus?.level ?: UsageLevel.NORMAL
                Text(
                    text = "●",
                    style = TextStyle(color = ColorProvider(levelColor(level, colors)), fontSize = 7.sp)
                )
                Spacer(GlanceModifier.width(4.dp))
                Text(
                    text = localization.t(other.provider.labelKey),
                    style = TextStyle(color = ColorProvider(colors.muted), fontSize = 10.sp)
                )
                Spacer(GlanceModifier.width(6.dp))
                if (fraction != null) {
                    LinearProgressIndicator(
                        progress = fraction,
                        modifier = GlanceModifier.defaultWeight().height(4.dp),
                        color = ColorProvider(levelColor(focus!!.level, colors)),
                        backgroundColor = ColorProvider(colors.elevated)
                    )
                    Spacer(GlanceModifier.width(6.dp))
                } else {
                    Spacer(GlanceModifier.defaultWeight())
                }
                Text(
                    text = if (focus != null) widgetValueText(focus, localization, settings, other.provider) else "-",
                    style = TextStyle(color = ColorProvider(colors.text), fontSize = 10.sp, fontWeight = FontWeight.Medium)
                )
            }
        }
    }
}

@Composable
private fun RowScope.WidgetRingsBlock(
    card: ProviderCardState,
    localization: Localization,
    settings: AppSettings,
    colors: NenpiColors
) {
    Column(modifier = GlanceModifier.defaultWeight().padding(2.dp)) {
        val focus = card.snapshot?.focusWindow
        val level = focus?.level ?: UsageLevel.NORMAL
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "●",
                style = TextStyle(color = ColorProvider(levelColor(level, colors)), fontSize = 7.sp)
            )
            Spacer(GlanceModifier.width(4.dp))
            Text(
                text = localization.t(card.provider.labelKey),
                style = TextStyle(color = ColorProvider(colors.muted), fontSize = 10.sp)
            )
        }
        Spacer(GlanceModifier.height(4.dp))
        Box(modifier = GlanceModifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            RingGauge(
                window = focus,
                provider = card.provider,
                localization = localization,
                settings = settings,
                colors = colors,
                size = 56.dp,
                ringColor = if (focus != null) levelColor(focus.level, colors) else colors.faint
            )
        }
        Spacer(GlanceModifier.height(2.dp))
        Text(
            text = if (focus != null) localization.t(focus.id.labelKey) else "-",
            style = TextStyle(color = ColorProvider(colors.muted), fontSize = 10.sp)
        )
    }
}

private fun ringValueText(
    window: UsageWindow,
    localization: Localization,
    settings: AppSettings,
    provider: ProviderId
): String {
    val showDollars = if (provider == ProviderId.COMMAND_CODE) settings.showCommandCodeDollars else true
    return when (val value = window.value) {
        is WindowValue.Percent -> formatPercent(value.points)
        is WindowValue.Credits -> if (showDollars) formatMoney(value.money) else "-"
        is WindowValue.MoneyAmount -> {
            val fraction = window.fraction
            when {
                !showDollars -> fraction?.takeIf { it.isFinite() }?.let { formatPercent(it * 100) } ?: "-"
                fraction != null && fraction.isFinite() -> formatPercent(fraction * 100)
                else -> formatMoney(Money(value.used, value.currency))
            }
        }
    }
}

private fun urgency(snapshot: ProviderSnapshot?): Int {
    val level = snapshot?.focusWindow?.level ?: UsageLevel.NORMAL
    return when (level) {
        UsageLevel.NORMAL -> 0
        UsageLevel.WARNING -> 1
        UsageLevel.REACHED -> 2
    }
}

private fun widgetValueText(window: UsageWindow, localization: Localization, settings: AppSettings, provider: ProviderId): String {
    val showDollars = if (provider == ProviderId.COMMAND_CODE) settings.showCommandCodeDollars else true
    return when (val value = window.value) {
        is WindowValue.MoneyAmount -> {
            if (!showDollars) {
                window.fraction?.let { formatPercent(it * 100) } ?: "-"
            } else {
                val used = formatMoney(Money(value.used, "USD"))
                if (value.cap != null) localization.t("window.of", used, formatMoney(Money(value.cap, "USD"))) else used
            }
        }
        is WindowValue.Percent -> formatPercent(value.points)
        is WindowValue.Credits -> {
            if (!showDollars) "-" else localization.t("window.left", formatMoney(value.money))
        }
    }
}

internal fun formatPercent(points: Double): String = String.format(Locale.US, "%.0f%%", points)

private fun formatMoney(money: Money): String {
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
