package com.safi.safi_app

import android.content.ContentValues
import android.content.Context
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import java.io.File

/// حفظ نص الترجمة وترجمتها كملف PDF منسّق.
///
/// النص نفسه بيتقري ويُنسخ جوّه التطبيق (شاشة النص والترجمة)؛ الملف اللي
/// بيتحفظ من هنا هو الـPDF بس.
///
/// الملف بيتحفظ في Download/«مجلد الترجمات» عن طريق MediaStore، فبيبان في
/// تطبيق الملفات من غير أي صلاحية خاصة. الرسم بالـPdfDocument والـStaticLayout
/// (مكتبة أندرويد نفسها) عشان العربي يطلع متصل ومن اليمين للشمال، ومفيش أي
/// اعتماد خارجي.
internal object SubtitleExport {
    private const val FOLDER = "ترجمات"
    private const val PAGE_WIDTH = 595   // A4 عند 72 نقطة/بوصة
    private const val PAGE_HEIGHT = 842
    private const val MARGIN = 42

    data class Request(
        val title: String,
        val meta: List<String>,
        val paragraphs: List<String>,
    )

    /// بيرجّع اسم الملف المحفوظ، أو null لو ماقدرش.
    fun save(context: Context, request: Request): String? =
        savePdf(context, baseName(request.title), request)

    /// اسم ملف آمن من العنوان: من غير محارف ممنوعة، ومش طويل.
    fun baseName(title: String): String {
        val cleaned = title.trim()
            .replace(Regex("""[\\/:*?"<>|\u0000-\u001F]"""), " ")
            .replace(Regex("""\s+"""), " ")
            .trim()
            .take(80)
        return if (cleaned.isEmpty()) "الترجمة" else cleaned
    }

    /// «Movies/Safi/ترجمات»: مجموعة Files بتقبل «Movies» كأول مجلد،
    /// ومجموعة Downloads كانت بترفض أي حاجة بره Download/Documents.
    private fun relativePath(): String = "Download/Safi/$FOLDER/"

    /// اسم مش موجود قبل كده: (1)، (2) … من غير ما نكتب فوق ملف المستخدم.
    private fun uniqueName(context: Context, base: String, extension: String): String {
        val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        fun exists(candidate: String): Boolean {
            val projection = arrayOf(MediaStore.Downloads._ID)
            val selection = "${MediaStore.Downloads.DISPLAY_NAME}=? AND ${MediaStore.Downloads.RELATIVE_PATH}=?"
            context.contentResolver.query(
                collection,
                projection,
                selection,
                arrayOf(candidate, relativePath()),
                null,
            )?.use { cursor -> return cursor.count > 0 }
            return false
        }
        var candidate = "$base.$extension"
        var index = 1
        while (exists(candidate)) {
            candidate = "$base ($index).$extension"
            index++
        }
        return candidate
    }

    /// صف MediaStore مبدئي (IS_PENDING) اتقفل قبل ما الملف يتكتب: بيتشال،
    /// وإلا بيفضل صف مخفي بحجم صفر في مجلد التنزيلات للأبد.
    private fun dropOrphan(context: Context, uri: Uri?) {
        if (uri == null) return
        try {
            context.contentResolver.delete(uri, null, null)
        } catch (_: Throwable) {
        }
    }

    /// الاسم اللي MediaStore حسمه فعلًا: ممكن يزوّد رقم لو الاسم متعارض مع
    /// ملف مش بتاعنا، فالسطر اللي بيقول للمستخدم اسم الملف يبقى صح.
    private fun readBackName(context: Context, uri: Uri, fallback: String): String {
        val name = try {
            context.contentResolver.query(
                uri,
                arrayOf(MediaStore.Downloads.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                val index = cursor.getColumnIndex(MediaStore.Downloads.DISPLAY_NAME)
                if (index >= 0 && cursor.moveToFirst()) cursor.getString(index) else null
            }
        } catch (_: Throwable) {
            null
        }
        return if (name.isNullOrBlank()) fallback else name
    }

    private fun savePdf(context: Context, base: String, request: Request): String? {
        val document = PdfDocument()
        var inserted: Uri? = null
        try {
            val body = TextPaint().apply {
                textSize = 12f
                color = 0xFF111111.toInt()
                isAntiAlias = true
            }
            val heading = TextPaint(body).apply {
                textSize = 17f
                isFakeBoldText = true
            }
            val meta = TextPaint(body).apply {
                textSize = 10.5f
                color = 0xFF555555.toInt()
            }
            val width = (PAGE_WIDTH - MARGIN * 2).toFloat()
            val bottomLimit = (PAGE_HEIGHT - MARGIN).toFloat()
            var page = document.startPage(
                PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, 1).create(),
            )
            var canvas = page.canvas
            var y = MARGIN.toFloat()

            // رقم الصفحة في وسط الهامش السفلي: ملف مذاكرة بيتقرا على
            // موبايل، والرجوع لصفحة معيّنة من غير رقم مش ممكن.
            fun pageNumber() {
                val footer = TextPaint(meta).apply {
                    textSize = 9f
                    color = 0xFF999999.toInt()
                }
                val label = (document.pages.size + 1).toString()
                val layout = StaticLayout.Builder
                    .obtain(label, 0, label.length, footer, width.toInt())
                    .setAlignment(Layout.Alignment.ALIGN_CENTER)
                    .build()
                canvas.save()
                canvas.translate(MARGIN.toFloat(), (PAGE_HEIGHT - MARGIN + 14).toFloat())
                layout.draw(canvas)
                canvas.restore()
            }

            fun newPage() {
                pageNumber()
                document.finishPage(page)
                page = document.startPage(
                    PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, document.pages.size + 1).create(),
                )
                canvas = page.canvas
                y = MARGIN.toFloat()
            }

            // الرسم سطر بسطر مش فقرة ورا فقرة: فقرة طويلة (وكلام الترجمة
            // المتصلة كله فقرات طويلة) كانت بتتقص عند آخر الصفحة أو بتسيب
            // نص صفحة فاضي. السطر الكامل بس اللي بينزل صفحة جديدة.
            fun draw(text: String, paint: TextPaint, spacing: Float) {
                if (text.isBlank()) return
                val direction = if (isArabic(text)) {
                    TextDirectionHeuristics.RTL
                } else {
                    TextDirectionHeuristics.LTR
                }
                val layout = StaticLayout.Builder
                    .obtain(text, 0, text.length, paint, width.toInt())
                    .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                    .setTextDirection(direction)
                    .setLineSpacing(0f, 1.25f)
                    .build()
                for (line in 0 until layout.lineCount) {
                    val top = layout.getLineTop(line).toFloat()
                    val bottom = layout.getLineBottom(line).toFloat()
                    val height = bottom - top
                    if (y + height > bottomLimit) newPage()
                    canvas.save()
                    // المارجن الشمال هو نقطة الصفر للرسم حتى في العربي:
                    // ALIGN_NORMAL بيعمل المحاذاة جوه عرض الـlayout نفسه.
                    canvas.translate(MARGIN.toFloat(), y - top)
                    // هامش صغير تحت السطر: القص على حد السطر بالظبط بيقص
                    // حواف الحروف العربية الهابطة.
                    canvas.clipRect(0f, top, width, bottom + 2f)
                    layout.draw(canvas)
                    canvas.restore()
                    y += height
                }
                y += spacing
            }

            draw(request.title, heading, 8f)
            for (line in request.meta) draw(line, meta, 3f)
            y += 6f
            for (paragraph in request.paragraphs) draw(paragraph, body, 10f)

            pageNumber()
            document.finishPage(page)
            val name = uniqueName(context, base, "pdf")
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, "application/pdf")
                put(MediaStore.Downloads.RELATIVE_PATH, relativePath())
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            // Files الأول (بيقبل Movies/...)، وDownloads كاحتياطي.
            val collections = listOf(
                MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
                MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
            )
            var inserted: Uri? = null
            for (collection in collections) {
                inserted = try {
                    context.contentResolver.insert(collection, values)
                } catch (_: Throwable) {
                    null
                }
                if (inserted != null) break
            }
            val uri: Uri = inserted ?: return null
            inserted = uri
            val stream = context.contentResolver.openOutputStream(uri)
                ?: throw IllegalStateException("openOutputStream returned null")
            stream.use { document.writeTo(it) }
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            context.contentResolver.update(uri, values, null, null)
            // نداء اختياري: MediaStore بيعرف الملف، بس بعض تطبيقات الملفات
            // والجاليري بتقرا الفهرس القديم لحد ما المسح يمشي.
            try {
                val path = File(
                    Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_DOWNLOADS,
                    ),
                    "$FOLDER/$name",
                ).absolutePath
                MediaScannerConnection.scanFile(context, arrayOf(path), null, null)
            } catch (_: Throwable) {
            }
            return readBackName(context, uri, name)
        } catch (t: Throwable) {
            PlayTraceNative.mark(
                "PUBLISH_FAIL",
                mapOf(
                    "where" to "subtitle",
                    "err" to (t.javaClass.simpleName + ": " + (t.message ?: "")).take(300),
                ),
            )
            dropOrphan(context, inserted)
            return null
        } finally {
            try {
                document.close()
            } catch (_: Throwable) {
            }
        }
    }

    /// النص فيه حروف عربية؟ (بيتحدد بالمدى الأساسي للعربي وأشكاله).
    fun isArabic(text: String): Boolean =
        text.any { it.code in 0x0600..0x06FF || it.code in 0x0750..0x077F || it.code in 0xFB50..0xFEFF }
}
