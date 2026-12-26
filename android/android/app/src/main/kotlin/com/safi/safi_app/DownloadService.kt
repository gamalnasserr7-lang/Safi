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
/// كل تنزيل ليه إشعاره: مع أكتر من تنزيل شغّال في نفس الوقت (الطابور بيسمح
/// لحد ٥)، إشعار واحد كان بيخلّي تقدّم عملية يغطّي على التانية، وزرار «إلغاء»
/// كان بياخد رقم آخر عملية كتبت تقدّمها مش العملية اللي المستخدم شايفها.
class DownloadService : Service() {

    companion object {
        private const val CHANNEL_ID = "safi_downloads"

        /// أساس أرقام الإشعارات؛ كل عملية بتاخد رقم فوقه.
        private const val NOTIFICATION_ID_BASE = 4711

        /// أقصى عدد أرقام بنوزّعها. الطابور بيسمح بـ٥ في نفس الوقت، فالرقم
        /// ده واسع وبيتلفّ على نفسه.
        private const val SLOT_COUNT = 24

        private const val ACTION_START = "safi.download.START"
        private const val ACTION_UPDATE = "safi.download.UPDATE"
        private const val ACTION_CANCEL = "safi.download.CANCEL"
        private const val ACTION_STOP = "safi.download.STOP"

        private const val EXTRA_PERCENT = "percent"
        private const val EXTRA_ETA = "eta"
        private const val EXTRA_JOB = "jobId"

        /// أرقام الإشعارات الموزّعة على العمليات الشغّالة.
        private val slots = java.util.Collections.synchronizedMap(mutableMapOf<String, Int>())
        private var nextSlot = 0

        @Synchronized
        private fun slotFor(jobId: String): Int {
            slots[jobId]?.let { return it }
            nextSlot = (nextSlot % SLOT_COUNT) + 1
            val id = NOTIFICATION_ID_BASE + nextSlot
            slots[jobId] = id
            return id
        }

        @Synchronized
        private fun slotOf(jobId: String?): Int? = if (jobId == null) null else slots[jobId]

        @Synchronized
        private fun releaseSlot(jobId: String?): Int? = if (jobId == null) null else slots.remove(jobId)

        private fun hasJobs(): Boolean = slots.isNotEmpty()

        fun start(context: Context, jobId: String) {
            send(context, ACTION_START, jobId, 0, 0)
        }

        fun update(context: Context, jobId: String, percent: Int, etaSeconds: Long) {
            send(context, ACTION_UPDATE, jobId, percent, etaSeconds)
        }

        /// إشعار عملية خلصت. من غير كده الإشعار بيفضل شايف تقدّم قديم لما
        /// يكون فيه تنزيل تاني شغّال.
        fun forget(context: Context, jobId: String) {
            val id = releaseSlot(jobId) ?: return
            try {
                context.getSystemService(NotificationManager::class.java)?.cancel(id)
            } catch (t: Throwable) {
                // الإشعار مش أساسي.
            }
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
                val jobId = intent.getStringExtra(EXTRA_JOB)
                if (jobId.isNullOrBlank()) {
                    finish()
                } else {
                    foreground(slotFor(jobId), build(0, 0, jobId, slotFor(jobId)))
                }
            }
            ACTION_UPDATE -> {
                val jobId = intent.getStringExtra(EXTRA_JOB)
                val slot = slotOf(jobId)
                // عملية خلصت قبل كده أو مش معروفة: مفيش إشعار يتحدّث. ومهم إننا
                // منعملش حاجة من غير startForeground، لأن النظام بيعتبر إن
                // الخدمة اتشغّلت كأمامية ومابدأتش، وده بيرمي استثناء.
                if (jobId == null || slot == null) return START_NOT_STICKY
                val percent = intent.getIntExtra(EXTRA_PERCENT, 0)
                val eta = intent.getLongExtra(EXTRA_ETA, 0)
                foreground(slot, build(percent, eta, jobId, slot))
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
                    // إشعار العملية دي بس هو اللي بيتشال: الباقي شغّال.
                    cancelNotification(releaseSlot(jobId))
                }
                // مابنقفلش الخدمة هنا: الـplugin بيقفلها لما آخر عملية تخلص،
                // وإلا التنزيلات التانية بتفقد الخدمة الأمامية وبتتقفل معاها.
                if (!hasJobs()) finish()
            }
            ACTION_STOP -> finish()
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /// الخدمة الأمامية بنفس الإشعار. النظام بيتطلب startForeground بعد كل
    /// startForegroundService، حتى لو الخدمة كانت شغّالة قبل كده.
    private fun foreground(id: Int, notification: Notification) {
        try {
            startForeground(id, notification)
        } catch (t: Throwable) {
            // لو النظام رفض الخدمة الأمامية، بنقفلها بهدوء والتنزيل بيكمّل.
            finish()
        }
    }

    private fun cancelNotification(id: Int?) {
        if (id == null) return
        try {
            getSystemService(NotificationManager::class.java)?.cancel(id)
        } catch (t: Throwable) {
            // الإشعار مش أساسي.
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
        val manager = try {
            getSystemService(NotificationManager::class.java)
        } catch (t: Throwable) {
            null
        }
        synchronized(slots) {
            for (id in slots.values) {
                try {
                    manager?.cancel(id)
                } catch (t: Throwable) {
                    // تجاهل
                }
            }
            slots.clear()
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

    private fun build(percent: Int, etaSeconds: Long, jobId: String?, slot: Int): Notification {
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
            // رقم الطلب = رقم الإشعار: كل عملية ليها PendingIntent لوحدها،
            // فزرار «إلغاء» بيوصل لصاحب الإشعار مش لآخر عملية كتبت تقدّمها.
            val cancel = PendingIntent.getService(
                this,
                slot,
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
