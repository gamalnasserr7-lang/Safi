package com.safi.safi_app

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import java.io.OutputStream

/// مجلد النص («نص فقط») — مستقل تمامًا عن مجلد الفيديو.
///
/// القرار: لو المستخدم اختار مجلد بـSAF، النص بيتكتب جوّه المجلد ده فعلًا
/// عن طريق DocumentsContract، والصلاحية محفوظة (takePersistableUriPermission)
/// فبتفضل بعد إعادة التشغيل. لو الصلاحية اتشالت، بيرجّع REVOKED صريح، ومفيش
/// fallback صامت لمكان تاني.
object SafiTextFolder {
    private const val PREFS = "safi.textfolder.v1"
    private const val KEY_TREE = "tree"

    /// نتيجة الكتابة: نجاح بمسار، أو سبب واضح.
    const val OK = "ok"
    const val REVOKED = "revoked"
    const val FAILED = "failed"
    const val EMPTY = "empty"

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

    fun takePermission(context: Context, uri: Uri) {
        try {
            context.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: Throwable) {
            // مش كل مزوّد بيدّي صلاحية محفوظة: الشجرة بتفضل متخزنة، والكتابة
            // بتتحقق منها وقتها.
        }
    }

    /// المسار اللي بيتعرض للمستخدم من شجرة SAF، أو null لو مش مقروء.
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

    /// هل الصلاحية على المجلد المختار لسه شغالة؟
    fun permissionHeld(context: Context): Boolean {
        val tree = tree(context) ?: return true
        return try {
            context.contentResolver.openOutputStream(tree)?.use { true } ?: false
        } catch (_: SecurityException) {
            false
        } catch (_: Throwable) {
            false
        }
    }

    /// بيكتب [text] كملف `text/plain` اسمه [name].
    ///
    /// بيرجّع Map فيه: ok (نص المسار أو ""), err ("" أو سبب), dir (المجلد).
    /// الكتابة بتتحقق بعدها بحجم المستند، مش بمجرد إن الـstream اتفتح.
    fun writeText(context: Context, name: String, text: String): Map<String, String> {
        if (text.isBlank()) return result("", EMPTY, "")
        val tree = tree(context)
        if (tree == null) return writeToMediaStore(context, name, text)
        val parent = try {
            DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree),
            )
        } catch (_: Throwable) {
            return result("", FAILED, "")
        }
        val resolver = context.contentResolver
        val created = try {
            DocumentsContract.createDocument(resolver, parent, "text/plain", name)
        } catch (t: SecurityException) {
            return result("", REVOKED, "")
        } catch (_: Throwable) {
            return result("", FAILED, "")
        } ?: return result("", FAILED, "")
        val bytes = text.toByteArray(Charsets.UTF_8)
        val written = try {
            resolver.openOutputStream(created)?.use { out: OutputStream ->
                out.write(bytes)
                out.flush()
                true
            } ?: false
        } catch (t: SecurityException) {
            return result("", REVOKED, "")
        } catch (_: Throwable) {
            false
        }
        if (!written || documentSize(context, created) != bytes.size.toLong()) {
            try {
                DocumentsContract.deleteDocument(resolver, created)
            } catch (_: Throwable) {
            }
            return result("", FAILED, "")
        }
        return result(created.toString(), "", displayPath(tree) ?: "")
    }

    /// الافتراضي: Documents/Safi/الترجمات في MediaStore (نفس P5).
    private fun writeToMediaStore(
        context: Context,
        name: String,
        text: String,
    ): Map<String, String> {
        val resolver = context.contentResolver
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Files.getContentUri("external")
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.MediaColumns.RELATIVE_PATH, SAFI_TEXT_DEFAULT_DIR)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
        }
        var uri: Uri? = null
        return try {
            uri = resolver.insert(collection, values)
            if (uri == null) {
                result("", FAILED, "")
            } else {
                val bytes = text.toByteArray(Charsets.UTF_8)
                val out = resolver.openOutputStream(uri)
                    ?: return result("", FAILED, "")
                out.use {
                    it.write(bytes)
                    it.flush()
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val done = ContentValues().apply {
                        put(MediaStore.MediaColumns.IS_PENDING, 0)
                    }
                    resolver.update(uri, done, null, null)
                }
                result(uri.toString(), "", SAFI_TEXT_DEFAULT_DIR)
            }
        } catch (t: Throwable) {
            try {
                uri?.let { resolver.delete(it, null, null) }
            } catch (_: Throwable) {
            }
            result("", FAILED, "")
        }
    }

    private fun documentSize(context: Context, uri: Uri): Long {
        return try {
            context.contentResolver.openFileDescriptor(uri, "r")?.use { pfd ->
                pfd.statSize
            } ?: -1L
        } catch (_: Throwable) {
            -1L
        }
    }

    private fun result(ok: String, err: String, dir: String): Map<String, String> =
        mapOf("ok" to ok, "err" to err, "dir" to dir)
}

/// مسار مجلد النص الافتراضي في MediaStore (نفس P5 بالظبط).
/// النصوص والـPDF جوّه مجلد التطبيق: «Movies/Safi/ترجمات».
const val SAFI_TEXT_DEFAULT_DIR = "Movies/Safi/ترجمات"
