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
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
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
        // المرحلة ٢: مشغّل مملوك للخدمة. الواجهة لسه بتشغّل بالطريقة القديمة
        // لحد ما تتحوّل في المرحلة ال٣، فالأوامر دي مش مستعملة من الشاشة
        // بعد — الخدمة بتقدر تشغّل لوحدها لما تتطلب.
        const val ACTION_PREPARE = "com.safi.safi_app.PLAYER_PREPARE"
        const val ACTION_PLAY = "com.safi.safi_app.PLAYER_PLAY"
        const val ACTION_PAUSE = "com.safi.safi_app.PLAYER_PAUSE"
        const val ACTION_SEEK = "com.safi.safi_app.PLAYER_SEEK"
        const val ACTION_SPEED = "com.safi.safi_app.PLAYER_SPEED"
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
    /// جلسة الوسائط: من غيرها النظام مابيعتبرناش تطبيق بيشغّل وسائط،
    /// فبيقدر يجمّد العملية أو يقتلها وقت قفل الشاشة، ومابتظهرش أزرار
    /// على شاشة القفل ولا بتشتغل أزرار السماعة.
    private var session: MediaSessionCompat? = null
    /// وقفنا بسبب تركيز الصوت (مكالمة، تطبيق تاني شغّل صوت): بنكمّل لوحده
    /// لما التركيز يرجع، ومابنكمّلش لو المستخدم هو اللي وقف.
    private var pausedForFocus = false

    /// المشغّل بتاع الخدمة نفسه. لسه مش المستعمل الافتراضي: بيتفتح بس لما
    /// حد ينادي prepare، وده اللي بيخلّي الصوت مايقفش لو النشاط اتقفل أو
    /// اتقتل. ExoPlayer بيعيش هنا، مش جوه الـFlutter engine.
    private var player: ExoPlayer? = null
    private val positionHandler = Handler(Looper.getMainLooper())
    private var positionTick: Runnable? = null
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
                    publish()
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
        setupSession()
        requestFocus()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                releasePlayer()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_PREPARE -> {
                preparePlayer(
                    url = intent.getStringExtra("url") ?: "",
                    title = intent.getStringExtra("title") ?: title,
                    secret = intent.getBooleanExtra("secret", secret),
                    positionMs = intent.getLongExtra("positionMs", 0L),
                    speed = intent.getFloatExtra("speed", 1f),
                    autoPlay = intent.getBooleanExtra("playing", true),
                )
            }
            ACTION_PLAY -> player?.play()
            ACTION_PAUSE -> player?.pause()
            ACTION_SEEK -> player?.seekTo(intent.getLongExtra("positionMs", 0L))
            ACTION_SPEED -> player?.setPlaybackSpeed(intent.getFloatExtra("speed", 1f))
            ACTION_UPDATE -> {
                playing = intent.getBooleanExtra("playing", playing)
                title = intent.getStringExtra("title") ?: title
                secret = intent.getBooleanExtra("secret", secret)
                syncWakeLock()
                publish()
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
                publish()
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
                Notification.MediaStyle()
                    .setShowActionsInCompactView(0, 1, 2)
                    // .token هي توكن المنصة اللي MediaStyle بياخده، مش التوكن
                    // المتوافق بتاع MediaSessionCompat.
                    .setMediaSession(
                        session?.sessionToken?.token
                            as? android.media.session.MediaSession.Token,
                    ),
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
                    .setOnAudioFocusChangeListener { change -> onFocusChange(change) }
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

    /// تركيز الصوت: مكالمة أو تطبيق تاني خد الصوت = بنوقف، ولما يرجع
    /// بنكمّل بس لو إحنا اللي وقفنا بسببه. المستخدم اللي وقف بنفسه
    /// مايتشغّلش لوحده.
    private fun onFocusChange(change: Int) {
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS -> {
                if (playing) {
                    pausedForFocus = true
                    playing = false
                    push("toggle")
                    syncWakeLock()
                    publish()
                    refresh()
                }
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK,
            -> {
                if (playing) {
                    pausedForFocus = true
                    playing = false
                    push("toggle")
                    syncWakeLock()
                    publish()
                    refresh()
                }
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                if (pausedForFocus && !playing) {
                    pausedForFocus = false
                    playing = true
                    push("toggle")
                    syncWakeLock()
                    publish()
                    refresh()
                }
            }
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

    /// مشغّل الخدمة: بيعيش هنا بدل ما يعيش جوه الـFlutter engine، فقفل
    /// الشاشة أو قتل النشاط مابيوقفوش الصوت. نفس الجلسة (MediaSession) هي
    /// اللي بتتحكم فيه، والواجهة بتقرأ الموضع من قناة Flutter.
    private fun preparePlayer(
        url: String,
        title: String,
        secret: Boolean,
        positionMs: Long,
        speed: Float,
        autoPlay: Boolean,
    ) {
        if (url.isEmpty()) return
        this.title = title
        this.secret = secret
        val local = player ?: ExoPlayer.Builder(this).build().also { created ->
            // تركيز الصوت ملك الخدمة (requestFocus/abandonFocus) مش ملك
            // المشغّل: الاتنين لو طلبوه، الوقفة والرجوع بيتنافسوا على نفس
            // التركيز، والمستخدم بيشوف الصوت بيتشغّل لوحده بعد مكالمة.
            created.setAudioAttributes(
                androidx.media3.common.AudioAttributes.Builder()
                    .setUsage(androidx.media3.common.C.USAGE_MEDIA)
                    .setContentType(androidx.media3.common.C.AUDIO_CONTENT_TYPE_MOVIE)
                    .build(),
                false,
            )
            player = created
            created.addListener(object : Player.Listener {
                override fun onIsPlayingChanged(isPlaying: Boolean) {
                    playing = isPlaying
                    syncWakeLock()
                    publish()
                    refresh()
                    if (isPlaying) startPositionTick() else stopPositionTick()
                }

                override fun onPlaybackStateChanged(state: Int) {
                    if (state == Player.STATE_ENDED) push("ended")
                    publish()
                }
            })
        }
        local.setMediaItem(MediaItem.fromUri(url))
        local.setPlaybackSpeed(if (speed > 0f) speed else 1f)
        local.prepare()
        if (positionMs > 0L) local.seekTo(positionMs)
        local.playWhenReady = autoPlay
        playing = autoPlay
        syncWakeLock()
        publish()
        refresh()
    }

    private fun startPositionTick() {
        if (positionTick != null) return
        val tick = object : Runnable {
            override fun run() {
                val local = player ?: return
                try {
                    channel?.invokeMethod("position", local.currentPosition)
                } catch (_: Throwable) {
                }
                positionHandler.postDelayed(this, 500L)
            }
        }
        positionTick = tick
        positionHandler.postDelayed(tick, 500L)
    }

    private fun stopPositionTick() {
        positionTick?.let { positionHandler.removeCallbacks(it) }
        positionTick = null
    }

    private fun releasePlayer() {
        stopPositionTick()
        try {
            player?.release()
        } catch (_: Throwable) {
        }
        player = null
    }

    /// جلسة الوسائط: الأزرار بترجع لنفس مسار الإشعار (قناة Flutter)،
    /// فالمشغّل لسه هو اللي بيشغّل فعلاً في المرحلة دي، والجلسة بتقول
    /// للنظام إن فيه وسائط شغّالة وتدّي شاشة القفل أزرارها.
    private fun setupSession() {
        if (session != null) return
        val created = MediaSessionCompat(this, "safi")
        created.setCallback(object : MediaSessionCompat.Callback() {
            override fun onPlay() {
                pausedForFocus = false
                playing = true
                val local = player
                if (local != null) local.play() else push("toggle")
                syncWakeLock()
                requestFocus()
                publish()
                refresh()
            }

            override fun onPause() {
                pausedForFocus = false
                playing = false
                val local = player
                if (local != null) local.pause() else push("toggle")
                syncWakeLock()
                abandonFocus()
                publish()
                refresh()
            }

            override fun onSkipToNext() = push("next")

            override fun onSkipToPrevious() = push("prev")

            override fun onStop() {
                push("close")
                stopSelf()
            }
        })
        session = created
        created.isActive = true
        publish()
    }

    /// حالة الجلسة والبيانات اللي بتظهر على شاشة القفل. العنوان بيتحجب
    /// للخزنة زي الإشعار بالظبط.
    private fun publish() {
        val created = session ?: return
        created.setMetadata(
            MediaMetadataCompat.Builder()
                .putString(
                    MediaMetadataCompat.METADATA_KEY_TITLE,
                    if (secret) "صوت في الخلفية" else title.ifEmpty { "صافي" },
                )
                .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, "صافي")
                .build(),
        )
        val state = if (playing) {
            PlaybackStateCompat.STATE_PLAYING
        } else {
            PlaybackStateCompat.STATE_PAUSED
        }
        created.setPlaybackState(
            PlaybackStateCompat.Builder()
                .setActions(
                    PlaybackStateCompat.ACTION_PLAY or
                        PlaybackStateCompat.ACTION_PAUSE or
                        PlaybackStateCompat.ACTION_PLAY_PAUSE or
                        PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                        PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
                        PlaybackStateCompat.ACTION_STOP,
                )
                .setState(
                    state,
                    player?.currentPosition ?: PlaybackStateCompat.PLAYBACK_POSITION_UNKNOWN,
                    if (playing) 1f else 0f,
                )
                .build(),
        )
    }

    override fun onDestroy() {
        running = false
        releasePlayer()
        try {
            session?.isActive = false
            session?.release()
        } catch (_: Throwable) {
        }
        session = null
        releaseWakeLock()
        abandonFocus()
        try {
            unregisterReceiver(receiver)
        } catch (_: Throwable) {
        }
        super.onDestroy()
    }
}
