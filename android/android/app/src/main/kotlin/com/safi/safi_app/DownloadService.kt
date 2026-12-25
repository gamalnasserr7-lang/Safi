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
        private const val EXTRA_JOB = "jobId"

        fun start(context: Context, jobId: String) {
            send(context, ACTION_START, jobId, 0)
        }

        fun update(context: Context, jobId: String, percent: Int) {
            send(context, ACTION_UPDATE, jobId, percent)
        }

        fun stop(context: Context) {
            send(context, ACTION_STOP, "", 0)
        }

        private fun send(context: Context, action: String, jobId: String, percent: Int) {
            try {
                val intent = Intent(context, DownloadService::class.java).apply {
                    this.action = action
                    putExtra(EXTRA_JOB, jobId)
                    putExtra(EXTRA_PERCENT, percent)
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
                    startForeground(NOTIFICATION_ID, build(0, intent.getStringExtra(EXTRA_JOB)))
                } catch (t: Throwable) {
                    // لو النظام رفض الخدمة الأمامية، بنقفلها بهدوء والتنزيل بيكمّل.
                    finish()
                }
            }
            ACTION_UPDATE -> {
                val percent = intent.getIntExtra(EXTRA_PERCENT, 0)
                notify(percent, intent.getStringExtra(EXTRA_JOB))
            }
            ACTION_CANCEL -> {
                val jobId = intent.getStringExtra(EXTRA_JOB)
                if (!jobId.isNullOrBlank()) {
                    try {
                        YoutubeDL.getInstance().destroyProcessById(jobId)
                    } catch (t: Throwable) {
                        // مفيش عملية شغالة أصلًا.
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

    private fun notify(percent: Int, jobId: String?) {
        try {
            val manager = getSystemService(NotificationManager::class.java)
            manager?.notify(NOTIFICATION_ID, build(percent, jobId))
        } catch (t: Throwable) {
            // الإشعار مش أساسي للتنزيل.
        }
    }

    private fun build(percent: Int, jobId: String?): Notification {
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

        builder
            .setContentTitle("صافي — بيتنزّل")
            .setContentText("$percent%")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(true)

        if (percent > 0) builder.setProgress(100, percent.coerceIn(0, 100), false)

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
