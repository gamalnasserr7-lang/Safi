package com.safi.safi_app

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File

/// ينقل ملف نزّلناه في مساحة التطبيق إلى مكان عام يبان في الجاليري أو تطبيق الموسيقى.
///
/// من أندرويد 10 وطالع الطريقة الرسمية هي MediaStore مع RELATIVE_PATH،
/// فالفيديو بيروح Movies/Safi والصوت Music/Safi، والنظام بيفهرسه فورًا.
/// النسخة اللي قبل 10 بترجع لمجلد التطبيق نفسه لأن الكتابة في المجلدات العامة
/// محتاجة صلاحية على الأجهزة القديمة.
object MediaStoreSaver {

    private const val VIDEO_DIR = "Movies/Safi"
    private const val AUDIO_DIR = "Music/Safi"

    fun publish(context: Context, source: File, isAudio: Boolean): String {
        val relative = if (isAudio) AUDIO_DIR else VIDEO_DIR
        val mime = mimeFor(source)
        val displayName = safeDisplayName(source.name)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val collection = if (isAudio) {
                    MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                } else {
                    MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                }
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
                    put(MediaStore.MediaColumns.MIME_TYPE, mime)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, relative)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val resolver = context.contentResolver
                val uri = resolver.insert(collection, values)
                if (uri != null) {
                    resolver.openOutputStream(uri)?.use { output ->
                        source.inputStream().use { input -> input.copyTo(output) }
                    }
                    val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    resolver.update(uri, done, null, null)
                    // MediaStore بيغيّر الاسم لو فيه ملف بنفس الاسم (بيضيف " (1)"
                    // مثلًا)، فبنقرا الاسم اللي اتسجّل فعلًا. من غير كده المسار
                    // المحفوظ مش هيلاقي الملف لما المستخدم يدوس «فتح» أو
                    // «مشاركة».
                    val actualName = displayNameOf(resolver, uri) ?: displayName
                    source.delete()
                    return "$relative/$actualName"
                }
            } catch (t: Throwable) {
                // بنكمّل على الخطة التانية بدل ما نضيّع الملف.
            }
        }

        return keepInAppStorage(context, source, isAudio)
    }

    /// الاسم اللي MediaStore سجّله فعلًا للملف.
    private fun displayNameOf(resolver: ContentResolver, uri: Uri): String? {
        return try {
            resolver.query(
                uri,
                arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
        } catch (t: Throwable) {
            null
        }
    }

    /// خطة احتياطية: نسيب الملف في مجلد التطبيق، وهو مكان مضمون على كل نسخة.
    private fun keepInAppStorage(context: Context, source: File, isAudio: Boolean): String {
        return try {
            val dirName = if (isAudio) Environment.DIRECTORY_MUSIC else Environment.DIRECTORY_MOVIES
            val target = File(context.getExternalFilesDir(dirName) ?: context.filesDir, "Safi")
            target.mkdirs()
            val out = File(target, safeDisplayName(source.name))
            // حاجز أخير: لو الاسم لأي سبب طلّع الملف بره مجلد صافي، منسيبش الملف.
            if (!out.canonicalPath.startsWith(target.canonicalPath + File.separator)) {
                return source.absolutePath
            }
            // نفس وحدة التخزين، فـrenameTo بينقل الملف من غير ما يستهلك مساحة
            // إضافية. المهم على جهاز قرب يمتلي: النسخ كان بيحتاج مساحة قد الملف
            // تاني، ولو فشل الملف كان بيرجع لمسار مؤقت بيتمسح بعدها.
            if (source.renameTo(out)) return out.absolutePath
            source.inputStream().use { input -> out.outputStream().use { output -> input.copyTo(output) } }
            source.delete()
            out.absolutePath
        } catch (t: Throwable) {
            source.absolutePath
        }
    }

    /// اسم الملف اللي هيظهر للمستخدم، بعد تنظيفه من أي محاولة مسار.
    ///
    /// yt-dlp بينضّف عنوان الفيديو بنفسه، لكن ده آخر حاجز قبل MediaStore: من
    /// غير كده عنوان فيه "../" أو "/" يقدر يطلّع الملف بره مجلد صافي. بنشيل
    /// الفواصل وأي حرف تحكم، وبنسيب الامتداد لو كان معقول.
    private fun safeDisplayName(raw: String): String {
        val name = raw.trim()
        val dot = name.lastIndexOf('.')
        val rawExt = if (dot > 0) name.substring(dot + 1) else ""
        val ext = rawExt.lowercase().filter { it.isLetterOrDigit() }.take(8)
        val rawStem = if (dot > 0) name.substring(0, dot) else name
        val stem = rawStem
            .replace(Regex("[\\\\/\u0000-\u001F]"), " ")
            .replace("..", "_")
            .trim()
            .trimStart('.')
            .replace(Regex("\\s+"), " ")
            .ifBlank { "safi-${System.currentTimeMillis()}" }
            .take(120)
        return if (ext.isNotEmpty()) "$stem.$ext" else stem
    }

    private fun mimeFor(file: File): String {
        return when (file.extension.lowercase()) {
            "mp4" -> "video/mp4"
            "mkv" -> "video/x-matroska"
            "webm" -> "video/webm"
            "m4a" -> "audio/mp4"
            "mp3" -> "audio/mpeg"
            "opus" -> "audio/opus"
            "ogg" -> "audio/ogg"
            "aac" -> "audio/aac"
            else -> "application/octet-stream"
        }
    }
}
