package dev.mojoaar.nenpi.work

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import dev.mojoaar.nenpi.NenpiApplication
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.localization.Localization
import kotlinx.coroutines.flow.first

class LimitResetWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {
    override suspend fun doWork(): Result {
        val app = applicationContext as? NenpiApplication ?: return Result.failure()
        val settings = app.graph.settings.settings.first()
        if (!settings.limitNotificationsEnabled) return Result.success()
        val provider = inputData.getString("provider")?.let(ProviderId::fromKey) ?: return Result.success()
        val windowKey = inputData.getString("window") ?: return Result.success()
        val window = WindowId.entries.firstOrNull { it.key == windowKey } ?: return Result.success()
        val language = inputData.getString("language") ?: settings.language
        val localization = Localization.load(applicationContext, language)
        app.graph.notifications.deliverReset(provider, window, localization)
        return Result.success()
    }
}
