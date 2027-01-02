package com.safi.safi_app

import android.content.ContentResolver
import android.content.ContentValues
import android.content.ContentUris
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

    /// مجلد واحد للتطبيق كله: «Safi» في أول التخزين، وجواه مجلد لكل نوع.
    /// المستخدم طلب إن كل حاجة تبقى في مكان واحد منظّم بدل ما تكون مفرّقة
    /// بين Movies وMusic وDownload: «خليه اسمه مجلد صافي لما اضغط عليه
    /// يفتحه في الملفات في كل فولدرات التطبيق بشكل منظم».
    const val ROOT_DIR = "Safi"
    private const val VIDEO_DIR = "$ROOT_DIR/فيديو"
    /// مكان الترجمة: مجموعة Downloads بتقبل «Download» و«Documents» بس
    /// كأول مجلد. «Movies/Safi» عليها بترمي IllegalArgumentException،
    /// والملف كان بيروح لمساحة التطبيق بدل ما يبان للمستخدم.
    /// مجلد الترجمات والنصوص. المستخدم طلبه بنفسه: مجلد عربي جوّه Documents
    /// عشان يلاقي النص من غير ما يدوّر في مجلد التنزيلات.
    /// ملف النص والترجمة جانب ملف الـPDF في نفس المجلد: المستخدم بيدوّر
    /// على «ملفات الفيديو اللي نزّلتها» في مكان واحد، مش في تلات مجلدات.
    /// (الـ.srt بيفضل جنب الفيديو في مجلد الوسائط، والمشغّل بيلاقيه هناك.)
    private const val TRANSCRIPTS_DIR = "$ROOT_DIR/ترجمات"

    /// ملف الترجمة (.srt) بيفضل جنب الفيديو في مجلد الوسائط، مش في الترجمات.
    private const val SUBTITLE_DIR = "$ROOT_DIR/ترجمات"
    private const val AUDIO_DIR = "$ROOT_DIR/صوت"

    fun publish(
        context: Context,
        source: File,
        isAudio: Boolean,
        deleteSource: Boolean = true,
    ): String {
        val relative = if (isAudio) AUDIO_DIR else VIDEO_DIR
        val mime = mimeFor(source)
        val displayName = safeDisplayName(source.name)

        // المستخدم اختار مجلد تنزيل بنفسه؟ الملف بيتكتب جوّه المجلد ده فعلًا.
        // لو الكتابة فشلت (صلاحية اتشالت، مزوّد مش متاح) بنكمّل على
        // MediaStore بدل ما التنزيل يضيع.
        val chosen = SafiFolder.publish(context, source, mime, displayName)
        if (chosen != null) {
            if (deleteSource) {
                try {
                    source.delete()
                } catch (_: Throwable) {
                }
            }
            return chosen
        }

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
                    // نسخ كامل ومتحقق منه: openOutputStream ممكن ترجّع null
                    // (مساحة، صلاحية، مزوّد مش متاح)، وساعتها لو كمّلنا كنا
                    // بنعلّم الصف «خلص» وبنمسح الملف الأصلي — ضياع كامل.
                    if (!copyInto(resolver, uri, source)) {
                        try {
                            resolver.delete(uri, null, null)
                        } catch (t: Throwable) {
                            // صف معلّق: مش بيبان للمستخدم.
                        }
                        return keepInAppStorage(context, source, isAudio)
                    }
                    val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    resolver.update(uri, done, null, null)
                    // MediaStore بيغيّر الاسم لو فيه ملف بنفس الاسم (بيضيف " (1)"
                    // مثلًا)، فبنقرا الاسم اللي اتسجّل فعلًا. من غير كده المسار
                    // المحفوظ مش هيلاقي الملف لما المستخدم يدوس «فتح» أو
                    // «مشاركة».
                    val actualName = displayNameOf(resolver, uri) ?: displayName
                    if (deleteSource) source.delete()
                    // المسار المطلق مش النسبي: التطبيق بيشغّل الملف بنفسه،
                    // ومحتاج مسار يقدر يقراه زي ما هو.
                    val absolute = File(
                        Environment.getExternalStorageDirectory(),
                        "$relative/$actualName",
                    )
                    if (absolute.exists()) return absolute.absolutePath
                    return "$relative/$actualName"
                }
            } catch (t: Throwable) {
                // بنكمّل على الخطة التانية بدل ما نضيّع الملف.
            }
        }

        return keepInAppStorage(context, source, isAudio)
    }

    /// ينشر ملف نصي (ترجمة .vtt) جنب الفيديو في Movies/Safi.
    ///
    /// ملفات الترجمة مش فيديو ولا صوت، فمكانها مجموعة Downloads في MediaStore
    /// مع نفس المسار النسبي: بتظهر في تطبيق الملفات جنب الفيديو، وتقدر أي
    /// مشغّل يلاقيها. لو فشل أي حاجة، الملف بيفضل في مساحة التطبيق.
    /// [videoStem] اسم ملف الفيديو المحفوظ من غير امتداده: لو MediaStore
    /// غيّر اسم الفيديو لـ«العنوان (1).mp4»، الترجمة بتتسمّى «العنوان (1).srt»
    /// بدل «العنوان.srt»، والمشغّل بيلاقيها.
    fun publishText(
        context: Context,
        source: File,
        mime: String,
        videoStem: String? = null,
        relativeDir: String = TRANSCRIPTS_DIR,
    ): String {
        val extension = source.extension.ifEmpty { "srt" }
        // الاسم الاحتياطي بيتنضّف من بادئة الأرقام: اسم الملف المؤقت بيبدأ
        // بميكروثانية عشان يبقى فريد، ومكانش لازم يظهر في اسم المستخدم.
        val fallback = source.name.replaceFirst(Regex("^\\d+-"), "")
        val wanted = if (videoStem != null && videoStem.isNotBlank()) "$videoStem.$extension" else fallback
        val displayName = safeDisplayName(wanted)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                // مجموعة Downloads بترفض أي مسار أول مش Download أو
                // Documents، فمجلد «Safi/ترجمات» عليها بيرمي استثناء.
                // مجموعة Files بتقبل أي مسار، فبنبدأ بيها وبنرجع لـDownloads
                // لو مارضيتش.
                val collections = listOf(
                    MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
                    MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
                )
                val resolver = context.contentResolver
                var uri: Uri? = null
                for (collection in collections) {
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
                        put(MediaStore.MediaColumns.MIME_TYPE, mime)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, relativeDir)
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    uri = try {
                        resolver.insert(collection, values)
                    } catch (_: Throwable) {
                        null
                    }
                    if (uri != null) break
                }
                if (uri != null) {
                    // نسخ كامل ومتحقق منه: openOutputStream ممكن ترجّع null
                    // (مساحة، صلاحية، مزوّد مش متاح)، وساعتها لو كمّلنا كنا
                    // بنعلّم الصف «خلص» وبنمسح الملف الأصلي — ضياع كامل.
                    if (!copyInto(resolver, uri, source)) {
                        try {
                            resolver.delete(uri, null, null)
                        } catch (t: Throwable) {
                            // صف معلّق: مش بيبان للمستخدم.
                        }
                        return keepInAppStorage(context, source, false)
                    }
                    val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    resolver.update(uri, done, null, null)
                    // فهرس الوسائط بيتحدّث زي ملف الـPDF بالظبط: بعض
                    // تطبيقات الملفات بتقرا فهرس قديم لحد ما المسح يمشي.
                    try {
                        val actual = displayNameOf(resolver, uri) ?: displayName
                        android.media.MediaScannerConnection.scanFile(
                            context,
                            arrayOf(Environment.getExternalStorageDirectory().absolutePath + "/" + relativeDir + "/" + actual),
                            null,
                            null,
                        )
                    } catch (_: Throwable) {
                        // المسح مش شرط للنجاح: الصف موجود والملف مكتوب.
                    }
                    val actualName = displayNameOf(resolver, uri) ?: displayName
                    source.delete()
                    // المسار المطلق مش النسبي، زي ما بنعمل مع الفيديو بالظبط:
                    // المشغّل بيفتح ملف الترجمة من مسار، ومسار نسبي زي
                    // «Movies/Safi/x.srt» مش ملف على الجهاز.
                    val absolute = File(
                        Environment.getExternalStorageDirectory(),
                        "$relativeDir/$actualName",
                    )
                    if (absolute.exists()) return absolute.absolutePath
                    return "$relativeDir/$actualName"
                }
            } catch (t: Throwable) {
                // بنكمّل على مساحة التطبيق بدل ما نضيّع الملف.
            }
        }
        return keepInAppStorage(context, source, false)
    }

    /// بينسخ الملف لصف MediaStore ويتأكد إن كل البايتات اتكتبت.
    ///
    /// بيرجّع false لو مفيش stream أو لو النسخة ناقصة — واللي بينادي عليه
    /// بيمسح الصف المعلّق ويسيب الملف الأصلي في مساحة التطبيق.
    private fun copyInto(resolver: ContentResolver, uri: Uri, source: File): Boolean {
        return try {
            val output = resolver.openOutputStream(uri) ?: return false
            output.use { sink ->
                source.inputStream().use { input -> input.copyTo(sink) }
                sink.flush()
            }
            // الحجم لازم يطابق: نسخة ناقصة أخطر من فشل واضح.
            val expected = source.length()
            val written = writtenSize(resolver, uri)
            if (written != null) return written >= expected
            // حجم مجهول مش دليل نجاح: بنقرا الملف اللي اتكتب ونعدّ بايتاته.
            // قبل كده `written == null` كانت بتعتبر النسخة ناجحة، فصف ناقص
            // كان بيتعلّم «خلص» والملف الأصلي بيتمسح.
            countBytes(resolver, uri) == expected
        } catch (t: Throwable) {
            false
        }
    }

    /// حجم الملف اللي اتكتب في الصف: من الـfile descriptor، أو من عمود SIZE،
    /// أو null لو الاتنين مش متاحين.
    private fun writtenSize(resolver: ContentResolver, uri: Uri): Long? {
        try {
            resolver.openFileDescriptor(uri, "r")?.use { fd ->
                if (fd.statSize >= 0L) return fd.statSize
            }
        } catch (t: Throwable) {
            // بنجرّب العمود.
        }
        return try {
            resolver.query(uri, arrayOf(MediaStore.MediaColumns.SIZE), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst() && !cursor.isNull(0)) cursor.getLong(0) else null
                }
        } catch (t: Throwable) {
            null
        }
    }

    /// عدّ البايتات المقروءة فعلًا من الصف: تحقق نهائي لما الحجم مش معروف.
    private fun countBytes(resolver: ContentResolver, uri: Uri): Long {
        return try {
            resolver.openInputStream(uri)?.use { input ->
                var total = 0L
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    total += read
                }
                total
            } ?: -1L
        } catch (t: Throwable) {
            -1L
        }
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
            // إيموجي وعلامات تزيين: الاسم بيتحفظ في MediaStore وبيرجع في
            // مسار، وأجهزة كتير بتمسخ المحارف دي فيطلع ملف باسم مختلف عن
            // اللي حفظناه في الصف (والفتح والمشاركة يفضلوا يفشلوا).
            .replace(Regex("[\\p{So}\\p{Sk}\\uFE0F\\u200D]"), "")
            .replace("#", " ")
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

    /// المجلدات القديمة: الملفات اللي نزلت قبل ما نوفّد التطبيق كله في
    /// مجلد «Safi». بننقلها مرة واحدة بالمسار النسبي في MediaStore، والصف
    /// نفسه بيفضل زي ما هو (نفس الـURI ونفس الاسم).
    private val LEGACY_DIRS = listOf(
        "Movies/Safi" to VIDEO_DIR,
        "Music/Safi" to AUDIO_DIR,
        "Download/مجلد الترجمات" to TRANSCRIPTS_DIR,
        "Download/Safi" to TRANSCRIPTS_DIR,
        "Documents/Safi/الترجمات" to TRANSCRIPTS_DIR,
    )

    /// بينقل ملفات النسخ القديمة لمجلد «Safi» مرة واحدة.
    ///
    /// best-effort بالكامل: أي صف النظام مارضيش يحدّثه (مش من ملفاتنا، أو
    /// مجموعة بترفض المسار) بيفضل مكانه، والملف لسه بيتفتح من التطبيق.
    /// بترجّع قايمة باللي اتنقل: المسار القديم والجديد، عشان التطبيق يصلّح
    /// المسارات المحفوظة في السجل بدل ما يقول للمستخدم إن الملف مش موجود.
    fun migrateLegacyLayout(context: Context): List<Map<String, String>> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return emptyList()
        val resolver = context.contentResolver
        val collections = listOf(
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
        )
        val moved = mutableListOf<Map<String, String>>()
        val root = Environment.getExternalStorageDirectory().absolutePath
        for (collection in collections) {
            for ((legacy, target) in LEGACY_DIRS) {
                val from = if (legacy.endsWith("/")) legacy else "$legacy/"
                try {
                    resolver.query(
                        collection,
                        arrayOf(
                            MediaStore.MediaColumns._ID,
                            MediaStore.MediaColumns.DISPLAY_NAME,
                        ),
                        MediaStore.MediaColumns.RELATIVE_PATH + "=?",
                        arrayOf(from),
                        null,
                    )?.use { cursor ->
                        while (cursor.moveToNext()) {
                            val id = cursor.getLong(0)
                            val name = cursor.getString(1) ?: continue
                            val uri = ContentUris.withAppendedId(collection, id)
                            val values = ContentValues().apply {
                                put(MediaStore.MediaColumns.RELATIVE_PATH, "$target/")
                            }
                            try {
                                if (resolver.update(uri, values, null, null) > 0) {
                                    moved.add(
                                        mapOf(
                                            "old" to "$root/$from$name",
                                            "new" to "$root/$target/$name",
                                        ),
                                    )
                                }
                            } catch (_: Throwable) {
                                // صف مش من ملفاتنا: بيفضل مكانه.
                            }
                        }
                    }
                } catch (_: Throwable) {
                    // المجموعة مش متاحة أو المسار مش مقبول: بنكمّل.
                }
            }
        }
        if (moved.isNotEmpty()) {
            PlayTraceNative.mark("SAFI_LAYOUT", mapOf("moved" to moved.size.toString()))
        }
        return moved
    }
}
