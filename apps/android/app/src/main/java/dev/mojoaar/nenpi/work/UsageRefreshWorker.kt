package dev.mojoaar.nenpi.work

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import dev.mojoaar.nenpi.NenpiApplication
import dev.mojoaar.nenpi.widget.updateGlanceWidgets

class UsageRefreshWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {
    override suspend fun doWork(): Result {
        val app = applicationContext as? NenpiApplication ?: return Result.failure()
        return try {
            app.graph.usage.refreshAll()
            updateGlanceWidgets(applicationContext)
            Result.success()
        } catch (_: Exception) {
            Result.retry()
        }
    }
}
