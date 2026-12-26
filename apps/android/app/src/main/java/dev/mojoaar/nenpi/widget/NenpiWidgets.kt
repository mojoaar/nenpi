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
import dev.mojoaar.nenpi.MainActivity
import dev.mojoaar.nenpi.NenpiApplication
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.domain.CardState
import dev.mojoaar.nenpi.domain.DisplayStyle
import dev.mojoaar.nenpi.domain.Money
import dev.mojoaar.nenpi.domain.ProviderCardState
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.ThemeMode
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.UsageWindow
import dev.mojoaar.nenpi.domain.WindowValue
import dev.mojoaar.nenpi.domain.WidgetBackground
import dev.mojoaar.nenpi.domain.openCodePlanBadgeText
import dev.mojoaar.nenpi.localization.Localization
import kotlinx.coroutines.flow.first
import java.math.BigDecimal
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

data class WidgetData(
    val localization: Localization,
    val settings: AppSettings,
    val cards: List<ProviderCardState>,
    val dark: Boolean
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
    val dark = when (settings.themeMode) {
        ThemeMode.AUTO -> systemDark
        ThemeMode.LIGHT -> false
        ThemeMode.DARK -> true
    }
    return WidgetData(localization, settings, cards, dark)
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

internal fun widgetBackgroundColor(dark: Boolean, background: WidgetBackground): Color {
    val base = if (dark) Color(0xFF081E28) else Color(0xFFEEF5F7)
    return if (background == WidgetBackground.SEE_THROUGH) base.copy(alpha = 0.62f) else base
}

@Composable
private fun NenpiWidgetContent(data: WidgetData, style: DisplayStyle) {
    val background = widgetBackgroundColor(data.dark, data.settings.widgetBackground)
    val textColor = if (data.dark) Color(0xFFF1F7FA) else Color(0xFF0B2530)
    val muted = if (data.dark) Color(0xFF9DB6C2) else Color(0xFF45606D)
    val accent = Color(0xFFFFB02E)

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ColorProvider(background))
            .padding(12.dp)
            .clickable(actionStartActivity<MainActivity>())
    ) {
        Text(
            text = "Nenpi",
            style = TextStyle(
                color = ColorProvider(accent),
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold
            )
        )
        if (data.cards.isEmpty()) {
            Spacer(GlanceModifier.height(6.dp))
            Text(
                text = data.localization.t("widget.noProviders"),
                style = TextStyle(color = ColorProvider(muted), fontSize = 12.sp)
            )
        } else {
            Spacer(GlanceModifier.height(4.dp))
            when (style) {
                DisplayStyle.CARDS -> data.cards.forEach { card ->
                    WidgetProviderBlock(card, data.localization, data.settings, textColor, muted, compact = false)
                }
                DisplayStyle.DENSE -> data.cards.forEach { card ->
                    WidgetProviderBlock(card, data.localization, data.settings, textColor, muted, compact = true)
                }
                DisplayStyle.FOCUS -> {
                    val card = data.cards.maxByOrNull { urgency(it.snapshot) } ?: data.cards.first()
                    WidgetFocusBlock(card, data.localization, data.settings, textColor, muted, accent)
                }
                DisplayStyle.RINGS -> {
                    Row(modifier = GlanceModifier.fillMaxWidth()) {
                        data.cards.take(3).forEachIndexed { index, card ->
                            if (index > 0) Spacer(GlanceModifier.width(10.dp))
                            WidgetRingsBlock(card, data.localization, data.settings, textColor, muted, accent)
                        }
                    }
                }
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

@Composable
private fun WidgetProviderBlock(
    card: ProviderCardState,
    localization: Localization,
    settings: AppSettings,
    textColor: Color,
    muted: Color,
    compact: Boolean
) {
    Column(
        modifier = GlanceModifier
            .fillMaxWidth()
            .padding(6.dp)
    ) {
        Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = localization.t(card.provider.labelKey),
                style = TextStyle(color = ColorProvider(textColor), fontSize = 12.sp, fontWeight = FontWeight.Bold)
            )
            val plan = if (card.provider == ProviderId.OPEN_CODE_GO) {
                openCodePlanBadgeText(settings.openCodePlan) ?: card.snapshot?.planName
            } else {
                card.snapshot?.planName
            }
            if (!plan.isNullOrBlank()) {
                Text(
                    text = "  $plan",
                    style = TextStyle(color = ColorProvider(muted), fontSize = 10.sp)
                )
            }
        }
        val snapshot = card.snapshot
        if (snapshot == null) {
            Text(
                text = localization.t(card.errorKey ?: "state.missingKey"),
                style = TextStyle(color = ColorProvider(muted), fontSize = 10.sp)
            )
        } else {
            val windows = if (compact) snapshot.windows.take(1) else snapshot.windows.take(2)
            windows.forEach { window ->
                Row(modifier = GlanceModifier.fillMaxWidth()) {
                    Text(
                        text = localization.t(window.id.labelKey),
                        style = TextStyle(color = ColorProvider(muted), fontSize = 10.sp)
                    )
                    Spacer(GlanceModifier.width(6.dp))
                    Text(
                        text = widgetValueText(window, localization, settings, card.provider),
                        style = TextStyle(color = ColorProvider(textColor), fontSize = 10.sp, fontWeight = FontWeight.Medium)
                    )
                }
            }
        }
    }
}

@Composable
private fun WidgetFocusBlock(
    card: ProviderCardState,
    localization: Localization,
    settings: AppSettings,
    textColor: Color,
    muted: Color,
    accent: Color
) {
    Column(
        modifier = GlanceModifier
            .fillMaxWidth()
            .padding(8.dp)
    ) {
        Text(
            text = localization.t(card.provider.labelKey),
            style = TextStyle(color = ColorProvider(muted), fontSize = 11.sp, fontWeight = FontWeight.Bold)
        )
        val snapshot = card.snapshot
        if (snapshot == null) {
            Text(
                text = localization.t(card.errorKey ?: "state.missingKey"),
                style = TextStyle(color = ColorProvider(muted), fontSize = 11.sp)
            )
        } else {
            val focus = snapshot.focusWindow
            if (focus != null) {
                Text(
                    text = localization.t(focus.id.labelKey),
                    style = TextStyle(color = ColorProvider(accent), fontSize = 11.sp)
                )
                Text(
                    text = widgetValueText(focus, localization, settings, card.provider),
                    style = TextStyle(color = ColorProvider(textColor), fontSize = 20.sp, fontWeight = FontWeight.Bold)
                )
            }
        }
    }
}

@Composable
private fun WidgetRingsBlock(
    card: ProviderCardState,
    localization: Localization,
    settings: AppSettings,
    textColor: Color,
    muted: Color,
    accent: Color
) {
    Column(modifier = GlanceModifier.fillMaxWidth().padding(4.dp)) {
        Text(
            text = localization.t(card.provider.labelKey),
            style = TextStyle(color = ColorProvider(muted), fontSize = 10.sp)
        )
        val snapshot = card.snapshot
        if (snapshot == null) {
            Text(
                text = "-",
                style = TextStyle(color = ColorProvider(muted), fontSize = 12.sp)
            )
        } else {
            val focus = snapshot.focusWindow
            if (focus != null) {
                Text(
                    text = widgetValueText(focus, localization, settings, card.provider),
                    style = TextStyle(color = ColorProvider(accent), fontSize = 16.sp, fontWeight = FontWeight.Bold)
                )
                Text(
                    text = localization.t(focus.id.labelKey),
                    style = TextStyle(color = ColorProvider(muted), fontSize = 10.sp)
                )
            }
        }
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
