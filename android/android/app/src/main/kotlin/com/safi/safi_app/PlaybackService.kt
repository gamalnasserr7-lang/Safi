package com.safi.safi_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.IBinder
import io.flutter.plugin.common.MethodChannel

/// صوت في الخلفية: خدمة أمامية بتخلي التشغيل مستمر والشاشة مقفولة، مع
/// إشعار فيه تشغيل/إيقاف، اللي قبله، اللي بعده، وقفل.
///
/// ليه خدمة أصلاً: من أندرويد ٨ النظام بيقتل العملية في الخلفية، فالصوت
/// بيقطع بعد ثواني من قفل الشاشة. الخدمة الأمامية هي الطريقة الرسمية إن
/// التشغيل يفضل شغّال، وأندرويد ١٤+ بيفرض نوع صريح (mediaPlayback).
internal class PlaybackService : Service() {

    companion object {
        const val ACTION_START = "com.safi.safi_app.PLAYBACK_START"
        const val ACTION_UPDATE = "com.safi.safi_app.PLAYBACK_UPDATE"
        const val ACTION_STOP = "com.safi.safi_app.PLAYBACK_STOP"
        const val ACTION_PLAY_PAUSE = "com.safi.safi_app.PLAYBACK_PLAY_PAUSE"
        const val ACTION_NEXT = "com.safi.safi_app.PLAYBACK_NEXT"
        const val ACTION_PREV = "com.safi.safi_app.PLAYBACK_PREV"
        const val ACTION_CLOSE = "com.safi.safi_app.PLAYBACK_CLOSE"
        private const val CHANNEL_ID = "safi_playback"
        private const val NOTIFICATION_ID = 7412

        /// القناة اللي الأوامر بترجع بيها لـFlutter. بتتظبط من MainActivity.
        @Volatile
        var channel: MethodChannel? = null

        @Volatile
        private var running = false

        fun isRunning(): Boolean = running

        /// الحالة الحقيقية من الخدمة نفسها، للتقارير. الرقم اللي بيتكتب
        /// من الواجهة ثابت بيخلي أثر كل جهاز كذبة.
        @Volatile
        var lastState: Map<String, String> = emptyMap()
    }

    private var playing = true
    private var title = ""
    /// فيديو من الخزنة: الإشعار على شاشة القفل بيبقى مخفي، والاسم العام
    /// بدل عنوان الفيديو.
    private var secret = false
    private var wakeLock: android.os.PowerManager.WakeLock? = null
    private var focusRequest: AudioFocusRequest? = null
    private val audioManager by lazy {
        getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                ACTION_PLAY_PAUSE -> {
                    playing = !playing
                    // الوقفة بتسيب قفل الاستيقاظ وتركيز الصوت؛ التشغيل
                    // بيرجّعهم. القفل اللي بيفضل ماسك بعد الوقفة بيمنع
                    // الجهاز ينام بلا سبب.
                    syncWakeLock()
                    if (!playing) abandonFocus() else requestFocus()
                    push("toggle")
                    refresh()
                }
                ACTION_NEXT -> push("next")
                ACTION_PREV -> push("prev")
                ACTION_CLOSE -> {
                    push("close")
                    stopSelf()
                }
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = true
        createChannel()
        // أندرويد ١٣+ (وtargetSdk 35) بيرفض registerReceiver من غير ما تقول
        // إذا كان المستقبل مكشوف للتطبيقات التانية ولا لأ، وبيرمي
        // SecurityException جوه onCreate — الخدمة كانت بتقع على الجهاز
        // (OnePlus CPH2465، أندرويد 15). الأزرار دي بتيجي من إشعار نفس
        // التطبيق، فمش مكشوفة لأي حد.
        val filter = IntentFilter().apply {
            addAction(ACTION_PLAY_PAUSE)
            addAction(ACTION_NEXT)
            addAction(ACTION_PREV)
            addAction(ACTION_CLOSE)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(receiver, filter)
        }
        requestFocus()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                playing = intent.getBooleanExtra("playing", playing)
                title = intent.getStringExtra("title") ?: title
                secret = intent.getBooleanExtra("secret", secret)
                syncWakeLock()
                refresh()
            }
            else -> {
                playing = intent?.getBooleanExtra("playing", true) ?: true
                title = intent?.getStringExtra("title") ?: title
                secret = intent?.getBooleanExtra("secret", false) ?: false
                // startForeground لازم يتنادى في أول ثواني الخدمة، وإلا
                // النظام بيرمي الاستثناء ويقتلها. النوع صريح: أندرويد ١٤+
                // بيرفض الخدمة الأمامية من غير نوع، وmediaPlayback هو
                // النوع اللي بيسمح بالتشغيل والشاشة مقفولة.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        NOTIFICATION_ID,
                        build(),
                        android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
                    )
                } else {
                    startForeground(NOTIFICATION_ID, build())
                }
                syncWakeLock()
            }
        }
        // START_STICKY: لو النظام قتل الخدمة، بيرجّعها. الأوامر بتيجي من
        // الواجهة على أي حال، فمفيش intent قديم بيتكرر.
        return START_STICKY
    }

    /// قفل استيقاظ جزئي: من غيره المعالج بينام بعد قفل الشاشة والخدمة
    /// شغالة، والصوت بيقطع. بيتشال مع الوقفة والوقف والقفل.
    private fun syncWakeLock() {
        val manager = getSystemService(android.os.PowerManager::class.java)
        if (manager == null) {
            PlayTraceNative.mark(
                "BG_AUDIO_SERVICE",
                mapOf("started" to "1", "wakelock" to "denied", "secret" to (if (secret) "1" else "0")),
            )
            return
        }
        try {
            // الشرط على isHeld مش على null: القفل بيخلص بعد ٦٠ دقيقة
            // والمرجع بيفضل مش null، فالصوت كان بيقطع بعد ساعة من غير ما
            // نرجع نحجزه.
            if (playing && (wakeLock == null || wakeLock?.isHeld != true)) {
                wakeLock = manager.newWakeLock(
                    android.os.PowerManager.PARTIAL_WAKE_LOCK,
                    "safi:playback",
                ).apply {
                    setReferenceCounted(false)
                    acquire(60L * 60L * 1000L)
                }
            } else if (!playing) {
                releaseWakeLock()
            }
        } catch (_: Throwable) {
            PlayTraceNative.mark(
                "BG_AUDIO_SERVICE",
                mapOf("started" to "1", "wakelock" to "failed", "secret" to (if (secret) "1" else "0")),
            )
            return
        }
        lastState = mapOf(
            "started" to "1",
            "wakelock" to (if (wakeLock?.isHeld == true) "held" else "released"),
            "playing" to (if (playing) "1" else "0"),
            "secret" to (if (secret) "1" else "0"),
        )
        PlayTraceNative.mark("BG_AUDIO_SERVICE", lastState)
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Throwable) {
        }
        wakeLock = null
    }

    private fun refresh() {
        val manager = getSystemService(NotificationManager::class.java)
        manager?.notify(NOTIFICATION_ID, build())
    }

    private fun push(action: String) {
        val target = channel ?: return
        try {
            target.invokeMethod("action", action)
        } catch (_: Throwable) {
        }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "التشغيل",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "أزرار التشغيل وهي شغّالة في الخلفية"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun build(): Notification {
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        fun action(code: String, icon: Int, label: String): Notification.Action {
            val pending = PendingIntent.getBroadcast(
                this,
                code.hashCode(),
                Intent(code).setPackage(packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            return Notification.Action.Builder(
                android.graphics.drawable.Icon.createWithResource(this, icon),
                label,
                pending,
            ).build()
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        builder
            .setContentTitle(if (secret) "صوت في الخلفية" else title.ifEmpty { "صافي" })
            .setContentText(if (playing) "بيتشغّل" else "واقف")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentIntent(open)
            .setOngoing(playing)
            .setOnlyAlertOnce(true)
            // الخزنة: الإشعار بيبان على شاشة القفل، فالعنوان الحقيقي مايظهرش.
            // VISIBILITY_SECRET بيخفيه على شاشة القفل المقفولة.
            .setVisibility(
                if (secret) Notification.VISIBILITY_SECRET else Notification.VISIBILITY_PUBLIC,
            )
            .addAction(
                action(ACTION_PREV, android.R.drawable.ic_media_previous, "اللي قبله"),
            )
            .addAction(
                action(
                    ACTION_PLAY_PAUSE,
                    if (playing) android.R.drawable.ic_media_pause
                    else android.R.drawable.ic_media_play,
                    if (playing) "إيقاف مؤقت" else "تشغيل",
                ),
            )
            .addAction(
                action(ACTION_NEXT, android.R.drawable.ic_media_next, "اللي بعده"),
            )
            .addAction(
                action(ACTION_CLOSE, android.R.drawable.ic_menu_close_clear_cancel, "قفل"),
            )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            // نمط الوسائط: الإشعار بياخد شكل مشغّل الوسائط في النظام،
            // والأزرار التلاتة الأولى بتظهر في الشكل المضغوط.
            builder.setStyle(
                Notification.MediaStyle().setShowActionsInCompactView(0, 1, 2),
            )
        }
        return builder.build()
    }

    /// تركيز الصوت: التطبيق بيطلب الصوت لنفسه، وبيسيبه لما يقف.
    private fun requestFocus() {
        val manager = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE)
                            .build(),
                    )
                    .setOnAudioFocusChangeListener { }
                    .build()
                focusRequest = request
                manager.requestAudioFocus(request)
            } else {
                @Suppress("DEPRECATION")
                manager.requestAudioFocus(
                    null,
                    AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN,
                )
            }
        } catch (_: Throwable) {
        }
    }

    private fun abandonFocus() {
        val manager = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { manager.abandonAudioFocusRequest(it) }
            } else {
                @Suppress("DEPRECATION")
                manager.abandonAudioFocus(null)
            }
        } catch (_: Throwable) {
        }
    }

    override fun onDestroy() {
        running = false
        releaseWakeLock()
        abandonFocus()
        try {
            unregisterReceiver(receiver)
        } catch (_: Throwable) {
        }
        super.onDestroy()
    }
}
