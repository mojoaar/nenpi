package dev.mojoaar.nenpi

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import dev.mojoaar.nenpi.domain.ThemeColor

fun applyAppIcon(context: Context, color: ThemeColor) {
    val pm = context.packageManager
    ThemeColor.entries.forEach { variant ->
        setEnabled(pm, aliasFor(context, variant), variant == color)
    }
}

private fun aliasFor(context: Context, color: ThemeColor): ComponentName = ComponentName(
    context.packageName,
    "${context.packageName}." + when (color) {
        ThemeColor.PETROL -> "MainActivityPetrol"
        ThemeColor.PURPLE -> "MainActivityPurple"
        ThemeColor.YELLOW -> "MainActivityYellow"
        ThemeColor.BLUE -> "MainActivityBlue"
        ThemeColor.RED -> "MainActivityRed"
        ThemeColor.BLACK -> "MainActivityBlack"
    }
)

private fun setEnabled(pm: PackageManager, component: ComponentName, enabled: Boolean) {
    val desired = if (enabled) {
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    } else {
        PackageManager.COMPONENT_ENABLED_STATE_DISABLED
    }
    if (pm.getComponentEnabledSetting(component) != desired) {
        pm.setComponentEnabledSetting(component, desired, PackageManager.DONT_KILL_APP)
    }
}
