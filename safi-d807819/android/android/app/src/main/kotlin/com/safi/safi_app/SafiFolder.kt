package com.safi.safi_app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import java.io.File

/// مكان التنزيل اللي المستخدم اختاره من نظام الملفات (SAF).
///
/// الإعداد لازم يكون حقيقي: لو المستخدم اختار مجلد، الملف بيتكتب جوّه
/// المجلد ده فعلًا عن طريق DocumentsContract، مش بنحفظ الاسم ونعرضه بس.
/// الصلاحية محفوظة (takePersistableUriPermission) فبتفضل بعد إعادة التشغيل.
object SafiFolder {
    private const val PREFS = "safi.folder.v1"
    private const val KEY_TREE = "tree"

    /// مسار الشجرة المختار، أو null لو لسه على الافتراضي.
    fun tree(context: Context): Uri? {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_TREE, null)
        if (raw.isNullOrBlank()) return null
        return try {
            Uri.parse(raw)
        } catch (_: Throwable) {
            null
        }
    }

    fun setTree(context: Context, uri: Uri?) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (uri == null) {
            prefs.edit().remove(KEY_TREE).apply()
        } else {
            prefs.edit().putString(KEY_TREE, uri.toString()).apply()
        }
    }

    /// المسار اللي بيتعرض للمستخدم: "Download/Safi" من شجرة SAF.
    fun displayPath(uri: Uri): String? {
        val docId = try {
            DocumentsContract.getTreeDocumentId(uri)
        } catch (_: Throwable) {
            return null
        }
        if (docId.isNullOrBlank()) return null
        val parts = docId.split(":", limit = 2)
        if (parts.size != 2) return null
        return parts[1].trim().trim('/')
    }

    /// بينشر [source] جوّه المجلد المختار. بيرجّع المسار للمستخدم، أو null
    /// لو مفيش مجلد مختار (ساعتها الطريق الافتراضي هو اللي بيشتغل).
    ///
    /// الفشل بيرجّع null كمان: المستدعي بيرجع لـMediaStore بدل ما التنزيل
    /// يضيع. الصلاحية الممحاة بترجّع null من غير استثناء.
    fun publish(context: Context, source: File, mime: String, name: String): String? {
        val tree = tree(context) ?: return null
        if (!source.isFile || source.length() <= 0L) return null
        val parent = try {
            DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree),
            )
        } catch (_: Throwable) {
            return null
        }
        val resolver = context.contentResolver
        // لو فيه ملف بنفس الاسم، DocumentsContract بيضيف (1) لوحده؛ بنقرا
        // الاسم اللي اتسجّل فعلًا عشان المسار المحفوظ يلاقي الملف.
        val created = try {
            DocumentsContract.createDocument(resolver, parent, mime, name)
        } catch (_: Throwable) {
            null
        } ?: return null
        val copied = try {
            resolver.openOutputStream(created)?.use { output ->
                source.inputStream().use { input -> input.copyTo(output) }
                true
            } ?: false
        } catch (_: Throwable) {
            false
        }
        if (!copied) {
            try {
                DocumentsContract.deleteDocument(resolver, created)
            } catch (_: Throwable) {
            }
            return null
        }
        val display = DocumentsContract.getDocumentId(created).split(":", limit = 2)
        val relative = display.getOrNull(1)?.trim()?.trim('/') ?: name
        return relative
    }

    /// الصلاحية بتتحفظ هنا: من غيرها الشجرة بتنتهي مع العملية والكتابة
    /// بترجع تفشل بعد إعادة تشغيل التطبيق.
    fun takePermission(context: Context, uri: Uri) {
        try {
            context.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: Throwable) {
        }
    }
}
