package com.safi.safi_app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * قناة صغيرة لتنزيل نسخة التحديث.
 *
 * قناة مستقلة عن قناة التنزيل العادية (`safi/ytdlp`) بقصد: مسار تنزيل
 * يوتيوب والمحرك مالوش أي علاقة بتحديث التطبيق، وخلطهم كان بيخلي أي غلط هنا
 * يلمس هناك.
 */
class UpdatePlugin(private val context: Context, messenger: BinaryMessenger) {

    private val channel = MethodChannel(messenger, "safi/update")

    fun register() {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> start(call.argument<String>("url"), call.argument<Number>("size"), result)
                "state" -> result.success(state())
                "cancel" -> {
                    UpdateDownloadService.cancel(context)
                    result.success(true)
                }
                // صلاحية الإشعارات: بنطلبها أول مرة يظهر فيها تحديث، مش عند
                // أول تشغيل، عشان الطلب يبقى له معنى للمستخدم.
                "notifications" -> result.success(requestNotifications())
                "canNotify" -> result.success(UpdateNotifications.canPost(context))
                // الفحص الدوري في الخلفية: بيتجدول عند كل فتح للتطبيق.
                "scheduleCheck" -> {
                    UpdateCheckJob.schedule(context)
                    result.success(true)
                }
                // تثبيت النسخة المنزّلة من غير أي تنزيل جديد.
                "installCached" -> result.success(UpdateDownloadService.installCached(context))
                // تثبيت نسخة نزلت بالفعل (زرار «تثبيت» بعد ما التنزيل يخلص).
                "install" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("NO_PATH", "مفيش مسار للنسخة.", null)
                    } else {
                        result.success(UpdateInstaller.install(context, path))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun start(rawUrl: String?, rawSize: Number?, result: MethodChannel.Result) {
        val url = try {
            UrlValidator.check(rawUrl)
        } catch (error: IllegalArgumentException) {
            result.error("BAD_URL", error.message, null)
            return
        }
        if (!url.startsWith("https://")) {
            result.error("BAD_URL", "تحديث التطبيق لازم يكون من https.", null)
            return
        }
        // الحجم المتوقع جاي من صفحة الإصدارات على GitHub: هو مرجع التحقق
        // بعد التنزيل، فمن غيره الملف الناقص بيعدّي.
        UpdateDownloadService.start(context, url, rawSize?.toLong() ?: 0L)
        result.success(true)
    }

    /// بيطلب صلاحية الإشعارات (أندرويد ١٣+) ويرجّع هل هي موجودة بعد الطلب.
    private fun requestNotifications(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        if (UpdateNotifications.canPost(context)) return true
        try {
            val activity = context as? Activity ?: return false
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 9912)
        } catch (t: Throwable) {
            return false
        }
        return UpdateNotifications.canPost(context)
    }

    private fun state(): Map<String, Any?> {
        val total = UpdateProgress.total
        val done = UpdateProgress.downloaded
        val fraction = if (total > 0) (done.toDouble() / total.toDouble()).coerceIn(0.0, 1.0) else null
        return mapOf(
            "phase" to UpdateProgress.phase,
            "downloaded" to done,
            "total" to total,
            "fraction" to fraction,
            "error" to UpdateProgress.error,
        )
    }
}
