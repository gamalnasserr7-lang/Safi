package com.safi.safi_app

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import java.io.File

/**
 * تثبيت نسخة التحديث بدوسة واحدة.
 *
 * الفكرة: من أندرويد ١٢ (API 31) التطبيق اللي معاه `REQUEST_INSTALL_PACKAGES`
 * ويحدّث نفسه يقدر يطلب من النظام إنه يثبّت من غير أي شاشة تأكيد
 * (`USER_ACTION_NOT_REQUIRED`)، بشرط إن التطبيق اللي بيتثبّت بيستهدف API 29+
 * — وده حالتنا. التوثيق الرسمي بيسمّي الحالة دي «Updating itself».
 *
 * قبل أندرويد ١٢ الميزة دي مش موجودة، فبنرجع لطريق شاشة التثبيت العادية:
 * دوسة واحدة في صافي، وبعدها تأكيد واحد من أندرويد. مفيش طريق تاني لتطبيق
 * عادي، والتطبيق مايقدرش يثبّت من غير إذن «تثبيت تطبيقات غير معروفة».
 */
object UpdateInstaller {

    const val ACTION_RESULT = "com.safi.safi_app.UPDATE_INSTALL_RESULT"
    private const val EXTRA_PATH = "path"
    private const val SESSION_NAME = "safi-update.apk"

    /**
     * بيبدأ التثبيت.
     *
     * بيرجّع:
     * - "installing": الجلسة اتعملت (صامتة على أندرويد ١٢+) أو شاشة النظام فتحت.
     * - "permission": الإذن ناقص وفتحنا شاشة السماح.
     * - "failed": حاجة وقفت.
     */
    fun install(context: Context, path: String): String {
        if (!InstallGate.canInstall(context)) {
            // بنسجّل المسار قبل ما نفتح شاشة السماح: أول ما يرجع، التثبيت
            // بيكمّل من نفس الملف بدل ما ينزّل النسخة كلها تاني.
            InstallGate.remember(path)
            return if (InstallGate.openSettings(context)) "permission" else "failed"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && commitSilently(context, path)) {
            return "installing"
        }
        return if (InstallGate.launch(context, path)) "installing" else "failed"
    }

    /**
     * جلسة PackageInstaller بإذن «من غير تدخّل المستخدم».
     *
     * بترجّع false لو حصل أي عطل قبل ما الجلسة تتسلّم، عشان نرجع لشاشة
     * التثبيت العادية بدل ما نسيب المستخدم من غير أي حاجة.
     */
    private fun commitSilently(context: Context, path: String): Boolean {
        val file = File(path)
        if (!file.exists() || file.length() < 1_000_000L) return false
        var sessionId = -1
        return try {
            val installer = context.packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            @Suppress("NewApi")
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            sessionId = installer.createSession(params)
            installer.openSession(sessionId).use { session ->
                file.inputStream().use { input ->
                    session.openWrite(SESSION_NAME, 0, file.length()).use { output ->
                        input.copyTo(output)
                        session.fsync(output)
                    }
                }
                val callback = Intent(context, InstallResultReceiver::class.java).apply {
                    action = ACTION_RESULT
                    putExtra(EXTRA_PATH, path)
                }
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                val pending = PendingIntent.getBroadcast(context, sessionId, callback, flags)
                session.commit(pending.intentSender)
            }
            true
        } catch (t: Throwable) {
            try {
                if (sessionId >= 0) context.packageManager.packageInstaller.abandonSession(sessionId)
            } catch (ignored: Throwable) {
                // الجلسة مش موجودة أصلًا.
            }
            false
        }
    }
}

/**
 * نتيجة جلسة التثبيت.
 *
 * أهم حالة: `STATUS_PENDING_USER_ACTION` — النظام قرر إنه محتاج تأكيد
 * المستخدم. بنجرّب نفتح الشاشة على طول، ولو أندرويد منع الفتح من الخلفية
 * (منع نشاط من الخلفية من أندرويد ١٠) بنبعت إشعار بدوسة واحدة، وده الطريق
 * المسموح.
 */
class InstallResultReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent == null || intent.action != UpdateInstaller.ACTION_RESULT) return
        val path = intent.getStringExtra("path") ?: ""
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirm = confirmIntent(intent)
                val opened = if (confirm == null) {
                    false
                } else {
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try {
                        context.startActivity(confirm)
                        true
                    } catch (t: Throwable) {
                        false
                    }
                }
                if (opened) {
                    UpdateProgress.finish(UpdateProgress.INSTALLING, null)
                } else if (path.isNotEmpty()) {
                    UpdateProgress.finish(UpdateProgress.PERMISSION, "دوس على الإشعار عشان تكمّل التثبيت.")
                    UpdateNotifications.showReadyToInstall(context, path)
                } else {
                    UpdateProgress.finish(UpdateProgress.FAILED, "مقدرتش أفتح شاشة التثبيت.")
                }
            }

            PackageInstaller.STATUS_SUCCESS -> {
                UpdateProgress.finish(UpdateProgress.DONE, null)
                UpdateNotifications.clear(context)
            }

            else -> {
                UpdateProgress.finish(UpdateProgress.FAILED, message(intent, status))
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun confirmIntent(intent: Intent): Intent? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_INTENT)
        }
    }

    /// رسالة عربية بدل نص أندرويد الخام، زي باقي مسار التحديث.
    private fun message(intent: Intent, status: Int): String {
        val raw = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""
        return when (status) {
            PackageInstaller.STATUS_FAILURE_ABORTED -> "اتلغى التثبيت."
            PackageInstaller.STATUS_FAILURE_BLOCKED -> "أندرويد رفض التثبيت. شيل الحظر من الإعدادات وجرّب تاني."
            PackageInstaller.STATUS_FAILURE_CONFLICT ->
                "النسخة اللي نزلت مش متوافقة مع المثبّتة. جرّب تنزّلها تاني."
            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
                "النسخة اللي نزلت مش متوافقة مع الجهاز ده."
            PackageInstaller.STATUS_FAILURE_INVALID -> "النسخة اللي نزلت مش سليمة. جرّب تنزّلها تاني."
            PackageInstaller.STATUS_FAILURE_STORAGE ->
                "مفيش مساحة كفاية لتثبيت التحديث."
            else -> if (raw.isBlank()) "التثبيت فشل." else "التثبيت فشل: $raw"
        }
    }
}
