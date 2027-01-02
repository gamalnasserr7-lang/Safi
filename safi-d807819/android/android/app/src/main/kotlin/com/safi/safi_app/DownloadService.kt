package com.safi.safi_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import com.yausername.youtubedl_android.YoutubeDL

/// جسر صغير بين الإشعار والـplugin.
///
/// الإشعار عارف رقم العملية بس، والـplugin هو اللي عنده العمليات الشغّالة
/// ومجلداتها. الجسر ده بيخلي «إلغاء» من الإشعار يمشي في نفس مسار الإلغاء
/// من التطبيق بالظبط.
object DownloadCancelBridge {
    @Volatile
    var handler: ((String) -> Unit)? = null
}

/// خدمة أمامية بسيطة: بتخلي النظام يعتبر التطبيق شغّال طول ما فيه تنزيل،
/// فالتنزيل بيكمّل والشاشة مقفولة أو المستخدم خرج من التطبيق.
///
/// مفيش أي شغل تنزيل هنا: التنزيل نفسه شغّال في YtdlpPlugin. الخدمة بس بتحمل
/// إشعار التقدّم وبتفضل العملية عايشة.
///
/// **إشعار واحد مجمّع**: قبل كده كان كل تنزيل بياخد إشعاره، فلو فيه ٥ في
/// الطابور كانت درج الإشعارات بيتملي، وكان صعب تعرف إجمالي اللي بيحصل. دلوقتي
/// فيه إشعار واحد بيقول كام تنزيل شغّال وإجمالي النسبة، وزرار واحد «إلغاء
/// الكل» بيلغي كل اللي شغّال. تفاصيل كل تنزيل مكانها التطبيق نفسه.
class DownloadService : Service() {

    companion object {
        private const val CHANNEL_ID = "safi_downloads"
        private const val NOTIFICATION_ID = 4711

        private const val ACTION_START = "safi.download.START"
        private const val ACTION_UPDATE = "safi.download.UPDATE"
        private const val ACTION_CANCEL_ALL = "safi.download.CANCEL_ALL"
        private const val ACTION_STOP = "safi.download.STOP"

        private const val EXTRA_PERCENT = "percent"
        private const val EXTRA_ETA = "eta"
        private const val EXTRA_JOB = "jobId"

        /// تقدّم كل عملية شغّالة، مفتاحها رقم العملية.
        private class JobProgress(val percent: Int, val etaSeconds: Long)

        private val jobs = java.util.Collections.synchronizedMap(mutableMapOf<String, JobProgress>())

        fun start(context: Context, jobId: String) {
            jobs[jobId] = JobProgress(0, 0)
            send(context, ACTION_START, jobId, 0, 0)
        }

        fun update(context: Context, jobId: String, percent: Int, etaSeconds: Long) {
            // التحديث بيتجاهل عملية خلصت أو مش معروفة، عشان إشعار مجمّع مايعرضش
            // رقم قديم من عملية اتشالت.
            if (!jobs.containsKey(jobId)) return
            jobs[jobId] = JobProgress(percent, etaSeconds)
            send(context, ACTION_UPDATE, jobId, percent, etaSeconds)
        }

        /// عملية خلصت: بتتشال من الحساب، ولو مفيش حاجة باقية الإشعار بيتقفل.
        fun forget(context: Context, jobId: String) {
            jobs.remove(jobId)
            send(context, ACTION_UPDATE, jobId, 0, 0)
        }

        fun stop(context: Context) {
            jobs.clear()
            send(context, ACTION_STOP, "", 0, 0)
        }

        private fun send(
            context: Context,
            action: String,
            jobId: String,
            percent: Int,
            etaSeconds: Long,
        ) {
            try {
                val intent = Intent(context, DownloadService::class.java).apply {
                    this.action = action
                    putExtra(EXTRA_JOB, jobId)
                    putExtra(EXTRA_PERCENT, percent)
                    putExtra(EXTRA_ETA, etaSeconds)
                }
                // خدمة أمامية للبدء بس: `startForegroundService` بيلزمنا
                // ننادي `startForeground` خلال ثواني، وإشارة «قف» أو «حدّث»
                // مالهاش إشعار يتعرض، فالنظام كان بيقتل التطبيق
                // (ForegroundServiceDidNotStartInTimeException) عند الإلغاء.
                val isStart = action == ACTION_START
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && isStart) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (t: Throwable) {
                // لو النظام رفض تشغيل الخدمة، التنزيل بيكمّل عادي بدون إشعار.
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "التنزيلات",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "تقدّم التنزيل في Safi"
                setShowBadge(false)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(channel)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START, ACTION_UPDATE -> {
                // لو مفيش أي عملية معروفة، مفيش إشعار يتعرض. ومهم إننا منعملش
                // حاجة من غير startForeground بعد startForegroundService، لأن
                // النظام بيرمي استثناء ساعتها.
                if (jobs.isEmpty()) {
                    finish()
                    return START_NOT_STICKY
                }
                foreground(build())
            }
            ACTION_CANCEL_ALL -> {
                val ids = jobs.keys.toList()
                val hook = DownloadCancelBridge.handler
                for (id in ids) {
                    if (hook != null) {
                        hook.invoke(id)
                    } else {
                        try {
                            YoutubeDL.getInstance().destroyProcessById(id)
                        } catch (t: Throwable) {
                            // العملية خلصت أصلًا.
                        }
                    }
                }
                jobs.clear()
                finish()
            }
            ACTION_STOP -> finish()
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /// الخدمة الأمامية بنفس الإشعار. النظام بيتطلب startForeground بعد كل
    /// startForegroundService، حتى لو الخدمة كانت شغّالة قبل كده.
    private fun foreground(notification: Notification) {
        try {
            startForeground(NOTIFICATION_ID, notification)
        } catch (t: Throwable) {
            // لو النظام رفض الخدمة الأمامية، بنقفلها بهدوء والتنزيل بيكمّل.
            finish()
        }
    }

    private fun finish() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (t: Throwable) {
            // تجاهل
        }
        stopSelf()
    }

    /// نص الوقت المتبقي: «باقي ٤٥ ث» أو «باقي ٣ د ٢٠ ث».
    private fun etaText(seconds: Long): String {
        if (seconds <= 0) return "باقي لحظات"
        if (seconds < 60) return "باقي $seconds ث"
        val minutes = seconds / 60
        val rest = seconds % 60
        if (minutes >= 60) {
            val hours = minutes / 60
            return "باقي $hours س $minutes د"
        }
        return if (rest == 0L) "باقي $minutes د" else "باقي $minutes د $rest ث"
    }

    /// إشعار واحد بيجمع كل العمليات: العدد، ومتوسط النسبة، وأبعد وقت متبقّي.
    private fun build(): Notification {
        val snapshot = synchronized(jobs) { jobs.values.toList() }
        val count = snapshot.size
        val percent = if (count == 0) 0 else snapshot.sumOf { it.percent } / count
        val eta = snapshot.maxOfOrNull { it.etaSeconds } ?: 0L

        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val title = if (count > 1) "Safi — $count تنزيل شغّال" else "Safi — بيتنزّل"
        val text = if (count > 1) "$percent% · ${etaText(eta)}" else "$percent% · ${etaText(eta)}"

        builder
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            // شريط تقدّم واحد بيمثّل متوسط اللي شغّال. النسبة لكل ملف لوحده
            // موجودة في التطبيق.
            .setProgress(100, percent.coerceIn(0, 100), false)

        val cancelAll = PendingIntent.getService(
            this,
            1,
            Intent(this, DownloadService::class.java).apply { action = ACTION_CANCEL_ALL },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        builder.addAction(
            Notification.Action.Builder(
                android.R.drawable.ic_menu_close_clear_cancel,
                if (count > 1) "إلغاء الكل" else "إلغاء",
                cancelAll,
            ).build()
        )

        return builder.build()
    }
}
