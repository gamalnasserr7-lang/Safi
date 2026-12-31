package com.safi.safi_app

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File

/// جسر صغير للتطبيق المساعد (com.safi.shield).
///
/// صافي مابيعملش شيل موسيقى ولا تمويه جوه التطبيق: بيبعت الملف للتطبيق
/// المساعد لو موجود. مفيش نسخ للفيديو، ومفيش file://، والصلاحية بتتغطى
/// بالـClipData عشان أندرويد ١٥ مايرميش SecurityException.
///
/// أي لوج هنا بلا مسارات وبلا عناوين: أسماء ونتائج بس.
object ShieldBridge {
    const val PACKAGE = "com.safi.shield"
    const val ACTION = "com.safi.shield.ACTION_PROCESS_VIDEO"

    /// نسخة العقد: لو المساعد اتغيّر، ده اللي يقول أي نسخة الطرفين.
    const val CONTRACT_VERSION = 1

    const val MODE_MUSIC_ONLY = "music_only"
    const val MODE_BLUR_ONLY = "blur_only"
    const val MODE_BOTH = "both"

    private val modes = setOf(MODE_MUSIC_ONLY, MODE_BLUR_ONLY, MODE_BOTH)

    /// متسطب **وفيه** نشاط مصدَّر بيستقبل الفيديو؟ الباكدج لوحده مش دليل:
    /// APK مسطّب بالجنب ممكن يعلن الباكدج من غير النشاط.
    fun isInstalled(context: Context): Boolean {
        val pm = context.packageManager
        val intent = Intent(ACTION).apply {
            setPackage(PACKAGE)
            type = "video/*"
            addCategory(Intent.CATEGORY_DEFAULT)
        }
        val resolved = try {
            pm.resolveActivity(intent, 0)
        } catch (_: Throwable) {
            null
        }
        return resolved != null
    }

    /// بيفتح المساعد على الفيديو. بيرجّع {ok, err, detail} — مفيش استثناء
    /// بيطلع للمستدعي.
    fun open(
        context: Context,
        videoPathOrUri: String,
        srtPathOrUri: String?,
        mode: String,
        title: String,
        positionMs: Long,
    ): Map<String, String> {
        if (!modes.contains(mode)) return fail("bad_mode", "")
        val video = resolve(context, videoPathOrUri) ?: return fail("missing_video", "")
        if (!readable(context, video)) return fail("missing_video", "")
        val srt = if (srtPathOrUri.isNullOrBlank()) {
            null
        } else {
            val resolved = resolve(context, srtPathOrUri)
            if (resolved == null || !readable(context, resolved)) {
                // الترجمة اختيارية: الفيديو يمشي من غيرها بدل ما العملية تفشل.
                null
            } else {
                resolved
            }
        }
        val intent = Intent(ACTION).apply {
            setPackage(PACKAGE)
            // setDataAndType مع بعض: setData بعد setType بيمسح النوع، والعكس
            // بيمسح البيانات.
            setDataAndType(video, "video/*")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            putExtra("mode", mode)
            putExtra("title", sanitizeTitle(title))
            putExtra("position_ms", positionMs)
            putExtra("contract_version", CONTRACT_VERSION)
        }
        // الأنواع صريحة لكل عنصر: الفيديو والـ.srt ممكن يبقوا من مزوّدين
        // مختلفين، والوصف لازم يوصفهم كلهم.
        try {
            intent.clipData = ClipData(
                "safi_shield",
                arrayOf("video/*", "application/x-subrip"),
                ClipData.Item(video),
            ).apply {
                if (srt != null) addItem(ClipData.Item(srt))
            }
        } catch (_: Throwable) {
            // لو الـClipData اترفض، الفلاج لوحده لسه بيغطي الفيديو.
        }
        return try {
            context.startActivity(intent)
            mapOf("ok" to "1", "err" to "", "detail" to "")
        } catch (t: android.content.ActivityNotFoundException) {
            fail("not_installed", "")
        } catch (t: SecurityException) {
            fail("denied", t.javaClass.simpleName)
        } catch (t: Throwable) {
            fail("failed", t.javaClass.simpleName)
        }
    }

    /// مسار أو content URI → content URI آمن. مفيش file:// خالص.
    private fun resolve(context: Context, raw: String): Uri? {
        val value = raw.trim()
        if (value.isEmpty()) return null
        if (value.startsWith("content://")) {
            return try {
                Uri.parse(value)
            } catch (_: Throwable) {
                null
            }
        }
        if (value.startsWith("file://")) {
            // ممنوع: بنحوّله لمسار وناخد URI من الـFileProvider.
            val path = try {
                Uri.parse(value).path
            } catch (_: Throwable) {
                null
            } ?: return null
            return fileUri(context, path)
        }
        return fileUri(context, value)
    }

    private fun fileUri(context: Context, path: String): Uri? {
        return try {
            val file = File(path)
            if (!file.isFile) return null
            FileProvider.getUriForFile(
                context,
                context.packageName + ".fileprovider",
                file,
            )
        } catch (_: Throwable) {
            null
        }
    }

    private fun readable(context: Context, uri: Uri): Boolean {
        return try {
            context.contentResolver.openInputStream(uri)?.use { true } ?: false
        } catch (_: Throwable) {
            false
        }
    }

    /// عنوان نضيف للعرض في المساعد: بلا مسارات وبلا روابط.
    private fun sanitizeTitle(raw: String): String {
        val clean = raw.replace(Regex("[\\r\\n\\t]+"), " ").trim()
        return if (clean.length <= 120) clean else clean.substring(0, 120)
    }

    private fun fail(err: String, detail: String): Map<String, String> =
        mapOf("ok" to "", "err" to err, "detail" to detail)
}
