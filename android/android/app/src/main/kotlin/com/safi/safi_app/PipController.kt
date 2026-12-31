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
        return builder.build()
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
