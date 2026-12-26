package dev.mojoaar.nenpi.notifications

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import dev.mojoaar.nenpi.MainActivity
import dev.mojoaar.nenpi.R
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.data.LimitAlertStore
import dev.mojoaar.nenpi.data.UsageRepository
import dev.mojoaar.nenpi.domain.LimitAlert
import dev.mojoaar.nenpi.domain.LimitAlertKind
import dev.mojoaar.nenpi.domain.LimitAlertTracker
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.domain.ProviderSnapshot
import dev.mojoaar.nenpi.domain.UsageLevel
import dev.mojoaar.nenpi.domain.WindowId
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.work.LimitResetWorker
import java.time.Instant
import java.util.Locale
import java.util.concurrent.TimeUnit

class LimitNotificationManager(context: Context, private val usage: UsageRepository) {
    private val appContext = context.applicationContext
    private val store = LimitAlertStore(appContext)
    private val notificationManager = NotificationManagerCompat.from(appContext)

    @Synchronized
    fun seedFromCurrentSnapshots() {
        val snapshots = usage.cachedSnapshots().values.toList()
        if (snapshots.isEmpty()) return
        val tracker = LimitAlertTracker(store.load())
        tracker.process(snapshots, seedOnly = true)
        store.save(tracker.state)
    }

    @Synchronized
    fun processSnapshots(
        snapshots: List<ProviderSnapshot>,
        settings: AppSettings,
        localization: Localization
    ) {
        if (!settings.limitNotificationsEnabled || !canNotify()) {
            cancelResetWork()
            return
        }
        val tracker = LimitAlertTracker(store.load())
        val alerts = tracker.process(snapshots)
        store.save(tracker.state)
        alerts.forEach { deliverAlert(it, localization) }
        syncResetWork(snapshots, localization.languageCode)
    }

    @Synchronized
    fun onNotificationsDisabled() {
        cancelResetWork()
        notificationManager.cancelAll()
    }

    @SuppressLint("MissingPermission")
    fun deliverReset(provider: ProviderId, window: WindowId, localization: Localization) {
        if (!canNotify()) return
        val builder = baseBuilder()
            .setContentTitle(localization.t(provider.labelKey))
            .setContentText(localization.t("notifications.reset"))
            .setSubText(localization.t(window.labelKey))
        notificationManager.notify("reset-${provider.key}-${window.key}".hashCode(), builder.build())
    }

    @SuppressLint("MissingPermission")
    private fun deliverAlert(alert: LimitAlert, localization: Localization) {
        val body = when (alert.kind) {
            LimitAlertKind.WARNING -> localization.t(
                "notifications.warning",
                String.format(Locale.US, "%.0f%%", alert.percent ?: 0.0)
            )
            LimitAlertKind.REACHED -> localization.t("window.limitReached")
        }
        val builder = baseBuilder()
            .setContentTitle(localization.t(alert.provider.labelKey))
            .setContentText(body)
            .setSubText(localization.t(alert.windowId.labelKey))
        notificationManager.notify(alert.id.hashCode(), builder.build())
    }

    private fun baseBuilder(): NotificationCompat.Builder {
        val intent = Intent(appContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(
            appContext,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(appContext, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_nenpi_flame)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
    }

    private fun canNotify(): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(appContext, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        return notificationManager.areNotificationsEnabled()
    }

    private fun syncResetWork(snapshots: List<ProviderSnapshot>, languageCode: String) {
        val workManager = WorkManager.getInstance(appContext)
        val existing = store.scheduledResetWorkNames
        val now = Instant.now()
        val desired = linkedSetOf<String>()
        for (snapshot in snapshots) {
            for (window in snapshot.windows) {
                val reset = window.resetAt ?: continue
                if (window.level != UsageLevel.REACHED || !reset.isAfter(now)) continue
                val name =
                    "nenpi-reset-${snapshot.provider.key}-${window.id.key}-${reset.epochSecond}-$languageCode"
                desired += name
                if (name !in existing) {
                    val delay = maxOf(1L, reset.epochSecond - now.epochSecond)
                    val request = OneTimeWorkRequestBuilder<LimitResetWorker>()
                        .setInitialDelay(delay, TimeUnit.SECONDS)
                        .setInputData(
                            workDataOf(
                                "provider" to snapshot.provider.key,
                                "window" to window.id.key,
                                "language" to languageCode
                            )
                        )
                        .build()
                    workManager.enqueueUniqueWork(name, ExistingWorkPolicy.KEEP, request)
                }
            }
        }
        for (name in existing - desired) {
            workManager.cancelUniqueWork(name)
        }
        store.scheduledResetWorkNames = desired
    }

    private fun cancelResetWork() {
        val workManager = WorkManager.getInstance(appContext)
        for (name in store.scheduledResetWorkNames) {
            workManager.cancelUniqueWork(name)
        }
        store.scheduledResetWorkNames = emptySet()
    }

    companion object {
        const val CHANNEL_ID = "limit_alerts"

        fun createChannel(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            val channel = NotificationChannel(
                CHANNEL_ID,
                context.getString(R.string.limit_channel_name),
                NotificationManager.IMPORTANCE_DEFAULT
            )
            manager.createNotificationChannel(channel)
        }
    }
}
