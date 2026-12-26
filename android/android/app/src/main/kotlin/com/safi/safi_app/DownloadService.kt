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
class DownloadService : Service() {

    companion object {
        private const val CHANNEL_ID = "safi_downloads"
        private const val NOTIFICATION_ID = 4711

        private const val ACTION_START = "safi.download.START"
        private const val ACTION_UPDATE = "safi.download.UPDATE"
        private const val ACTION_CANCEL = "safi.download.CANCEL"
        private const val ACTION_STOP = "safi.download.STOP"

        private const val EXTRA_PERCENT = "percent"
        private const val EXTRA_ETA = "eta"
        private const val EXTRA_JOB = "jobId"

        fun start(context: Context, jobId: String) {
            send(context, ACTION_START, jobId, 0, 0)
        }

        fun update(context: Context, jobId: String, percent: Int, etaSeconds: Long) {
            send(context, ACTION_UPDATE, jobId, percent, etaSeconds)
        }

        fun stop(context: Context) {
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
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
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
                description = "تقدّم التنزيل في صافي"
                setShowBadge(false)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(channel)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                try {
                    startForeground(NOTIFICATION_ID, build(0, 0, intent.getStringExtra(EXTRA_JOB)))
                } catch (t: Throwable) {
                    // لو النظام رفض الخدمة الأمامية، بنقفلها بهدوء والتنزيل بيكمّل.
                    finish()
                }
            }
            ACTION_UPDATE -> {
                val percent = intent.getIntExtra(EXTRA_PERCENT, 0)
                val eta = intent.getLongExtra(EXTRA_ETA, 0)
                notify(percent, eta, intent.getStringExtra(EXTRA_JOB))
            }
            ACTION_CANCEL -> {
                val jobId = intent.getStringExtra(EXTRA_JOB)
                if (!jobId.isNullOrBlank()) {
                    // بنمر على الـplugin الأول عشان العنصر يتعلّم «ملغي» في
                    // الواجهة، والخدمة الأمامية تقفل صح. لو مش مسجّل، بنفصل
                    // العملية على طول.
                    val hook = DownloadCancelBridge.handler
                    if (hook != null) {
                        hook.invoke(jobId)
                    } else {
                        try {
                            YoutubeDL.getInstance().destroyProcessById(jobId)
                        } catch (t: Throwable) {
                            // مفيش عملية شغالة أصلًا.
                        }
                    }
                }
                finish()
            }
            ACTION_STOP -> finish()
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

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

    private fun notify(percent: Int, etaSeconds: Long, jobId: String?) {
        try {
            val manager = getSystemService(NotificationManager::class.java)
            manager?.notify(NOTIFICATION_ID, build(percent, etaSeconds, jobId))
        } catch (t: Throwable) {
            // الإشعار مش أساسي للتنزيل.
        }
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

    private fun build(percent: Int, etaSeconds: Long, jobId: String?): Notification {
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

        val clamped = percent.coerceIn(0, 100)
        builder
            .setContentTitle("صافي — بيتنزّل")
            .setContentText("$clamped% · ${etaText(etaSeconds)}")
            .setSubText(etaText(etaSeconds))
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            // شريط تقدّم محدد (مش وهمي): النسبة والوقت المتبقي بيتحدّثوا مع
            // كل حدث من المحرك.
            .setProgress(100, clamped, false)

        if (!jobId.isNullOrBlank()) {
            val cancel = PendingIntent.getService(
                this,
                1,
                Intent(this, DownloadService::class.java).apply {
                    action = ACTION_CANCEL
                    putExtra(EXTRA_JOB, jobId)
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            @Suppress("DEPRECATION")
            builder.addAction(Notification.Action.Builder(android.R.drawable.ic_menu_close_clear_cancel, "إلغاء", cancel).build())
        }

        return builder.build()
    }
}
