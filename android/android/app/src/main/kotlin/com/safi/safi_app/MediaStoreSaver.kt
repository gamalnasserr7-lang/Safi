package com.safi.safi_app

import android.content.ContentValues
import android.content.Context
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

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val collection = if (isAudio) {
                    MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                } else {
                    MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                }
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, source.name)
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
                    source.delete()
                    return "$relative/${source.name}"
                }
            } catch (t: Throwable) {
                // بنكمّل على الخطة التانية بدل ما نضيّع الملف.
            }
        }

        return keepInAppStorage(context, source, isAudio)
    }

    /// خطة احتياطية: نسيب الملف في مجلد التطبيق، وهو مكان مضمون على كل نسخة.
    private fun keepInAppStorage(context: Context, source: File, isAudio: Boolean): String {
        return try {
            val dirName = if (isAudio) Environment.DIRECTORY_MUSIC else Environment.DIRECTORY_MOVIES
            val target = File(context.getExternalFilesDir(dirName) ?: context.filesDir, "Safi")
            target.mkdirs()
            val out = File(target, source.name)
            source.inputStream().use { input -> out.outputStream().use { output -> input.copyTo(output) } }
            source.delete()
            out.absolutePath
        } catch (t: Throwable) {
            source.absolutePath
        }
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
