package com.safi.safi_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

/**
 * إشعارات التحديث.
 *
 * قناة مستقلة عن قناة التنزيل اللي في `UpdateDownloadService`: قناة التنزيل
 * بتعرض النسبة وبتختفي لوحدها، والقناة دي بتفضل في الدرج لحد ما المستخدم
 * يدوس عليها أو يمسحها، لأنها بتقول حاجة لسه محصلتش: فيه إصدار جديد.
 */
object UpdateNotifications {

    /** المفتاح اللي MainActivity بتقراه عشان تفتح التطبيق على صف التحديث. */
    const val EXTRA_ROUTE = "safi.route"
    const val ROUTE_UPDATE = "update"

    private const val CHANNEL_ID = "safi_updates"
    private const val NOTIFICATION_ID = 4301

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "تحديثات صافي",
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            channel.description = "إشعار لما ينزل إصدار جديد لصافي"
            manager.createNotificationChannel(channel)
        } catch (t: Throwable) {
            // القناة كماليات: من غيرها الإشعار بيتبني بالإعداد الافتراضي.
        }
    }

    /** هل المستخدم سامح بالإشعارات؟ (أندرويد ١٣ وفوق بيسأل مرة واحدة) */
    fun canPost(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return try {
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } catch (t: Throwable) {
            false
        }
    }

    /** إشعار «فيه إصدار جديد»: الدوس عليه بيفتح التطبيق على صف التحديث. */
    fun showAvailable(context: Context, versionCode: Int) {
        ensureChannel(context)
        if (!canPost(context)) return
        try {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            val builder = builder(context)
                .setContentTitle("فيه إصدار جديد لصافي")
                .setContentText("دوس عشان تحدّث التطبيق.")
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentIntent(openApp(context, ROUTE_UPDATE))
                .setAutoCancel(true)
            manager.notify(NOTIFICATION_ID, builder.build())
        } catch (t: Throwable) {
            // الإشعار مش أساسي: الكارت الذهبي في الرئيسية بيفضل يعمل نفس الشغل.
        }
    }

    /**
     * إشعار «النسخة نزلت ومستنية التثبيت».
     *
     * بنستخدمه في الحالة الوحيدة اللي التثبيت فيها محتاج دوسة من المستخدم:
     * أندرويد منع فتح شاشة التثبيت من الخلفية، والإشعار هو الطريق المسموح.
     */
    fun showReadyToInstall(context: Context, path: String) {
        ensureChannel(context)
        if (!canPost(context)) return
        try {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            val builder = builder(context)
                .setContentTitle("تحديث صافي جاهز")
                .setContentText("دوس عشان تثبّته.")
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentIntent(openApp(context, ROUTE_UPDATE))
                .setAutoCancel(true)
            val install = InstallGate.intent(context, path)
            if (install != null) {
                val pending = PendingIntent.getActivity(
                    context,
                    12,
                    install,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                @Suppress("DEPRECATION")
                builder.addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_menu_save,
                        "تثبيت",
                        pending,
                    ).build(),
                )
            }
            manager.notify(NOTIFICATION_ID, builder.build())
        } catch (t: Throwable) {
            // نفس السبب: مش أساسي.
        }
    }

    fun clear(context: Context) {
        try {
            context.getSystemService(NotificationManager::class.java)?.cancel(NOTIFICATION_ID)
        } catch (t: Throwable) {
            // مفيش إشعار أصلًا.
        }
    }

    /** PendingIntent بيفتح التطبيق على مسار معيّن (بارد أو شغّال). */
    fun openApp(context: Context, route: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(EXTRA_ROUTE, route)
        }
        return PendingIntent.getActivity(
            context,
            route.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun builder(context: Context): Notification.Builder {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
    }
}
