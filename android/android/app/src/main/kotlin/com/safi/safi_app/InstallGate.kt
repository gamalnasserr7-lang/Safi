package com.safi.safi_app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

/**
 * تثبيت نسخة التحديث من جوّه التطبيق.
 *
 * أندرويد مايسمحش لتطبيق إنه يثبّت نفسه من غير إذن «تثبيت تطبيقات غير معروفة»،
 * والتطبيق نفسه مايقدرش يطلب الإذن ده: المستخدم لازم يفتح شاشة الإعدادات
 * ويسمح. فالكائن ده بيعمل حاجتين: بيفتح الشاشة الصح للتطبيق ده، وبيحفظ مسار
 * النسخة، وأول ما المستخدم يرجع بعد السماح التثبيت بيكمّل لوحده.
 *
 * الشاشة مختلفة من جهاز لجهاز (سامسونج مثلًا مابتحطّهاش في صفحة التطبيق)،
 * فبنجرّب الشاشات المعروفة بالترتيب.
 */
object InstallGate {

    /// مسار النسخة اللي مستنية إذن المستخدم.
    private var pendingPath: String? = null

    /// بينادى عليه قبل ما نفتح شاشة نظام بسبب التطبيق (شاشة إذن التثبيت
    /// أو مثبّت النظام). التطبيق بيوقف وهو بيعرضها، والرجوع منها مش خروج
    /// من التطبيق، فالخزنة ماتقفلش عليها.
    var externalLaunch: (() -> Unit)? = null

    /// هل التطبيق مسموح له يثبّت تطبيقات دلوقتي؟
    fun canInstall(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return try {
            context.packageManager.canRequestPackageInstalls()
        } catch (t: Throwable) {
            true
        }
    }

    /// بيفتح شاشة «تثبيت تطبيقات غير معروفة» الخاصة بالتطبيق.
    fun openSettings(context: Context): Boolean {
        val packageUri = Uri.parse("package:${context.packageName}")
        val candidates = listOf(
            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, packageUri),
            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri),
            Intent(Settings.ACTION_SECURITY_SETTINGS),
        )
        for (intent in candidates) {
            try {
                externalLaunch?.invoke()
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (t: Throwable) {
                // الشاشة دي مش موجودة على الجهاز: بنجرّب اللي بعدها.
            }
        }
        return false
    }

    /**
     * بيحاول يثبّت النسخة.
     *
     * بيرجّع "installing" لو شاشة التثبيت فتحت، و"permission" لو الإذن ناقص
     * وفتحنا شاشة السماح (التثبيت هيكمّل لوحده بعد الرجوع)، و"failed" لو
     * حصلت مشكلة.
     */
    fun install(context: Context, path: String): String {
        if (!canInstall(context)) {
            pendingPath = path
            return if (openSettings(context)) "permission" else "failed"
        }
        return if (launch(context, path)) "installing" else "failed"
    }

    /**
     * بيتنادى لما التطبيق يرجع للمقدمة (بعد شاشة السماح): لو الإذن بقى موجود
     * بيكمّل التثبيت على طول من غير ما المستخدم يدوس تاني.
     */
    fun resumeIfReady(context: Context): Boolean {
        val path = pendingPath ?: return false
        if (!canInstall(context)) return false
        pendingPath = null
        return launch(context, path)
    }

    /// هل فيه نسخة مستنية إذن؟
    fun hasPending(): Boolean = pendingPath != null

    /// بيسجّل مسار النسخة اللي مستنية إذن المستخدم.
    ///
    /// لازم بيتنادى في كل مكان بيفتح شاشة السماح، وإلا الرجوع من الشاشة
    /// مالوش أي معنى: التطبيق بيفضل شايف «تحديث متاح» وبيعيد التنزيل من الأول.
    fun remember(path: String) {
        pendingPath = path
    }

    /// بيفتح شاشة تثبيت النظام للملف المحفوظ.
    fun launch(context: Context, path: String): Boolean {
        val intent = intent(context, path) ?: return false
        return try {
            externalLaunch?.invoke()
            context.startActivity(intent)
            true
        } catch (t: Throwable) {
            false
        }
    }

    /**
     * Intent شاشة التثبيت نفسها، من غير ما تفتح.
     *
     * محتاجينها برّه هنا عشان إشعار «التحديث جاهز» يقدر يشيل زرار «تثبيت»
     * بيفتح الشاشة على طول: الدوسة على إشعار هي الطريق المسموح لفتح نشاط
     * من الخلفية من أندرويد ١٠.
     */
    fun intent(context: Context, path: String): Intent? {
        return try {
            val file = File(path)
            if (!file.exists() || file.length() < 1_000_000L) return null
            val uri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                file,
            )
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        } catch (t: Throwable) {
            null
        }
    }
}
