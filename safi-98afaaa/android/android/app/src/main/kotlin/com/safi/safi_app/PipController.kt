package com.safi.safi_app

import android.app.Activity
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.util.Rational
import io.flutter.plugin.common.MethodChannel

/// صورة في صورة: الدخول، وتحديث زرار التشغيل، ومعرفة إن المستخدم طلع منها.
///
/// كل حاجة تحتاج أندرويد ٨+ (API 26)، والـRemoteAction يحتاج ٨+ كمان.
/// على أقل من كده بنقول «مش مدعوم» بصراحة بدل ما الزرار يبقى ميّت.
internal class PipController(
    private val activity: Activity,
    private val channel: MethodChannel,
) {
    companion object {
        const val ACTION_TOGGLE = "com.safi.safi_app.PIP_TOGGLE"
    }

    private var registered = false
    private var playing = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == ACTION_TOGGLE) {
                channel.invokeMethod("pipToggle", null)
            }
        }
    }

    /// الحالة من النظام نفسه، مش من آخر حدث وصله للواجهة.
    ///
    /// أندرويد بيبعت «inactive» قبل ما يعلن إن النافذة المصغّرة فتحت، فالواجهة
    /// كانت بتستنى ٤٥٠ مللي وتقرّر. السؤال هنا بيرجّع الحقيقة وقت السؤال،
    /// والقرار بيبقى على حالة مقروءة مش على تخمين وقت.
    fun isActive(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return activity.isInPictureInPictureMode
    }

    fun supported(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return activity.packageManager.hasSystemFeature(
            PackageManager.FEATURE_PICTURE_IN_PICTURE,
        )
    }

    /// بيدخل PiP بنسبة صورة الفيديو، وزرار تشغيل/إيقاف جوه النافذة.
    fun enter(width: Int, height: Int, isPlaying: Boolean): Boolean {
        if (!supported()) return false
        playing = isPlaying
        return try {
            register()
            activity.setPictureInPictureParams(params(width, height, isPlaying))
            activity.enterPictureInPictureMode(params(width, height, isPlaying))
        } catch (t: Throwable) {
            false
        }
    }

    /// الصورة المصغّرة تتفتح لوحدها لما المستخدم يخرج من التطبيق وهو بيتفرج.
    ///
    /// من أندرويد ١٢ (API 31) ده بيتم بـsetAutoEnterEnabled على نفس
    /// الـPictureInPictureParams، والنظام بيدخل بنفسه من غير أي كود في
    /// onUserLeaveHint. على الأقدم بنحتفظ بالعلم، والـActivity بتسأل عنه في
    /// onUserLeaveHint.
    fun setAutoEnter(on: Boolean, width: Int, height: Int, isPlaying: Boolean): Boolean {
        if (!supported()) return false
        autoEnter = on
        playing = isPlaying
        if (width > 0 && height > 0) {
            lastWidth = width
            lastHeight = height
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return on
        return try {
            register()
            val builder = builderFor(lastWidth, lastHeight, isPlaying).apply {
                // الدخول التلقائي لما الجهاز يسيب التطبيق: لازم يكون مطلوب
            // AND الفيديو شغّال. من غير الشرط التاني، الخروج والتطبيق واقف
            // بيدخّل النافذة المصغّرة على فيديو متوقف.
            setAutoEnterEnabled(on && isPlaying)
            }
            activity.setPictureInPictureParams(builder.build())
            true
        } catch (t: Throwable) {
            false
        }
    }

    /// هل المفروض ندخل PiP لما المستخدم يخرج؟ (أقل من أندرويد ١٢)
    fun wantsAutoEnter(): Boolean = autoEnter && playing && supported()

    private var autoEnter = false

    /// الزرار جوه النافذة بيتغير مع حالة التشغيل.
    fun update(isPlaying: Boolean) {
        if (!supported()) return
        playing = isPlaying
        try {
            val width = lastWidth
            val height = lastHeight
            activity.setPictureInPictureParams(params(width, height, isPlaying))
        } catch (_: Throwable) {
        }
    }

    private var lastWidth = 16
    private var lastHeight = 9

    private fun params(width: Int, height: Int, isPlaying: Boolean): PictureInPictureParams {
        if (width > 0 && height > 0) {
            lastWidth = width
            lastHeight = height
        }
        return builderFor(lastWidth, lastHeight, isPlaying).build()
    }

    private fun builderFor(
        width: Int,
        height: Int,
        isPlaying: Boolean,
    ): PictureInPictureParams.Builder {
        val builder = PictureInPictureParams.Builder()
        if (lastWidth > 0 && lastHeight > 0) {
            // النسبة لازم تكون بين 0.418 و 2.39، وإلا النظام بيرفض بلا سبب واضح.
            val ratio = lastWidth.toDouble() / lastHeight.toDouble()
            val safe = ratio.coerceIn(0.5, 2.35)
            builder.setAspectRatio(Rational((safe * 100).toInt(), 100))
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val icon = if (isPlaying) {
                android.R.drawable.ic_media_pause
            } else {
                android.R.drawable.ic_media_play
            }
            val action = RemoteAction(
                Icon.createWithResource(activity, icon),
                if (isPlaying) "إيقاف مؤقت" else "تشغيل",
                if (isPlaying) "إيقاف مؤقت" else "تشغيل",
                android.app.PendingIntent.getBroadcast(
                    activity,
                    1001,
                    Intent(ACTION_TOGGLE).setPackage(activity.packageName),
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT or
                        android.app.PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            builder.setActions(listOf(action))
        }
        return builder
    }

    private fun register() {
        if (registered) return
        val filter = IntentFilter(ACTION_TOGGLE)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                activity.registerReceiver(receiver, filter)
            }
            registered = true
        } catch (_: Throwable) {
        }
    }

    fun dispose() {
        if (!registered) return
        try {
            activity.unregisterReceiver(receiver)
        } catch (_: Throwable) {
        }
        registered = false
    }
}
