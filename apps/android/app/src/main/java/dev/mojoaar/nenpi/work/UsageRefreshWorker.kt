package dev.mojoaar.nenpi.work

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import dev.mojoaar.nenpi.NenpiApplication
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.widget.updateGlanceWidgets
import kotlinx.coroutines.flow.first

class UsageRefreshWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {
    override suspend fun doWork(): Result {
        val app = applicationContext as? NenpiApplication ?: return Result.failure()
        return try {
            val settings = app.graph.settings.settings.first()
            val cards = app.graph.usage.refreshAll()
            val localization = Localization.load(applicationContext, settings.language)
            app.graph.notifications.processSnapshots(cards.values.mapNotNull { it.snapshot }, settings, localization)
            updateGlanceWidgets(applicationContext)
            Result.success()
        } catch (_: Exception) {
            Result.retry()
        }
    }
}
