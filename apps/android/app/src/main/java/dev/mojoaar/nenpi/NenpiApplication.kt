package dev.mojoaar.nenpi

import android.app.Application
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import dev.mojoaar.nenpi.data.AppGraph
import dev.mojoaar.nenpi.notifications.LimitNotificationManager
import dev.mojoaar.nenpi.work.UsageRefreshWorker
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import java.util.concurrent.TimeUnit

class NenpiApplication : Application() {
    lateinit var graph: AppGraph
        private set
    private val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    override fun onCreate() {
        super.onCreate()
        graph = AppGraph(this)
        LimitNotificationManager.createChannel(this)
        appScope.launch {
            val settings = graph.settings.settings.first()
            applyAppIcon(this@NenpiApplication, settings.appIconVariant)
            scheduleRefresh(settings.autoRefreshMinutes, settings.limitNotificationsEnabled)
        }
    }

    fun scheduleRefresh(autoRefreshMinutes: Int, limitNotificationsEnabled: Boolean) {
        try {
            val minutes = when {
                limitNotificationsEnabled -> 15
                autoRefreshMinutes > 0 -> autoRefreshMinutes
                else -> 0
            }
            val manager = WorkManager.getInstance(this)
            if (minutes <= 0) {
                manager.cancelUniqueWork(REFRESH_WORK)
                return
            }
            val request = PeriodicWorkRequestBuilder<UsageRefreshWorker>(minutes.toLong(), TimeUnit.MINUTES)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
            manager.enqueueUniquePeriodicWork(REFRESH_WORK, ExistingPeriodicWorkPolicy.UPDATE, request)
        } catch (error: Exception) {
            Log.w("NenpiApplication", "Failed to schedule background refresh", error)
        }
    }

    private companion object {
        const val REFRESH_WORK = "nenpi-usage-refresh"
    }
}
