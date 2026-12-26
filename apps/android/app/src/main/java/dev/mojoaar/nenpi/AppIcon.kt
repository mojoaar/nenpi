package dev.mojoaar.nenpi

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import dev.mojoaar.nenpi.domain.AppIconVariant

fun applyAppIcon(context: Context, variant: AppIconVariant) {
    val pm = context.packageManager
    val chosen = aliasFor(context, variant)
    val other = aliasFor(context, if (variant == AppIconVariant.TEAL) AppIconVariant.YELLOW else AppIconVariant.TEAL)
    setEnabled(pm, chosen, true)
    setEnabled(pm, other, false)
}

private fun aliasFor(context: Context, variant: AppIconVariant): ComponentName = when (variant) {
    AppIconVariant.TEAL -> ComponentName(context.packageName, "${context.packageName}.MainActivityTeal")
    AppIconVariant.YELLOW -> ComponentName(context.packageName, "${context.packageName}.MainActivityYellow")
}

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
