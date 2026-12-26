package dev.mojoaar.nenpi.domain

import kotlinx.serialization.Serializable
import java.time.Instant

enum class LimitAlertKind { WARNING, REACHED }

data class LimitAlert(
    val provider: ProviderId,
    val windowId: WindowId,
    val kind: LimitAlertKind,
    val percent: Double?,
    val resetAt: Instant?,
    val cycleKey: String
) {
    val id: String
        get() = "${provider.key}|${windowId.key}|${kind.name.lowercase()}|$cycleKey"
}

@Serializable
data class LimitAlertWindowState(
    val cycleKey: String,
    val warned: Boolean = false,
    val reached: Boolean = false
)

@Serializable
data class LimitAlertState(
    val windows: Map<String, LimitAlertWindowState> = emptyMap()
)

class LimitAlertTracker(initial: LimitAlertState = LimitAlertState()) {
    var state: LimitAlertState = initial
        private set

    fun process(snapshots: Collection<ProviderSnapshot>, seedOnly: Boolean = false): List<LimitAlert> {
        val alerts = mutableListOf<LimitAlert>()
        for (snapshot in snapshots) {
            alerts += process(snapshot, seedOnly)
        }
        return alerts
    }

    private fun process(snapshot: ProviderSnapshot, seedOnly: Boolean): List<LimitAlert> {
        val alerts = mutableListOf<LimitAlert>()
        val updated = state.windows.toMutableMap()
        for (window in snapshot.windows) {
            val key = "${snapshot.provider.key}|${window.id.key}"
            val cycleKey = window.resetAt?.epochSecond?.toString() ?: "none"
            var windowState = updated[key]?.takeIf { it.cycleKey == cycleKey }
                ?: LimitAlertWindowState(cycleKey)
            val level = window.level

            if (seedOnly) {
                if (level == UsageLevel.WARNING || level == UsageLevel.REACHED) windowState = windowState.copy(warned = true)
                if (level == UsageLevel.REACHED) windowState = windowState.copy(reached = true)
            } else {
                when (level) {
                    UsageLevel.WARNING -> {
                        if (!windowState.warned && !windowState.reached) {
                            alerts += LimitAlert(
                                provider = snapshot.provider,
                                windowId = window.id,
                                kind = LimitAlertKind.WARNING,
                                percent = window.fraction?.times(100),
                                resetAt = window.resetAt,
                                cycleKey = cycleKey
                            )
                            windowState = windowState.copy(warned = true)
                        }
                    }
                    UsageLevel.REACHED -> {
                        if (!windowState.reached) {
                            alerts += LimitAlert(
                                provider = snapshot.provider,
                                windowId = window.id,
                                kind = LimitAlertKind.REACHED,
                                percent = window.fraction?.times(100),
                                resetAt = window.resetAt,
                                cycleKey = cycleKey
                            )
                            windowState = windowState.copy(reached = true, warned = true)
                        } else if (!windowState.warned) {
                            windowState = windowState.copy(warned = true)
                        }
                    }
                    UsageLevel.NORMAL -> Unit
                }
            }
            updated[key] = windowState
        }
        state = LimitAlertState(updated)
        return alerts
    }
}
