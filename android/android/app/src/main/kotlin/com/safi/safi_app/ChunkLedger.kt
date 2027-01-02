package com.safi.safi_app

import java.io.File

/**
 * دفتر المقاطع اللي خلصت في تنزيل المسار السريع.
 *
 * المسار السريع بينزّل الملف مقاطع متوازية بكتابة مباشرة على الـoffset
 * بتاعها ([YoutubeFast]). من غير الدفتر ده، أي محاولة جديدة كانت بتعيد
 * تنزيل كل مقطع من الأول: المستخدم وصل ٨٥٪ في تقرير الجهاز، وقع الطلب،
 * ورجع الصف صفر — البايتات كانت على القرص ومحدش بصّ عليها.
 *
 * الدفتر ملف نصي صغير جنب الملف: سطر أول فيه نسخة الصيغة وحجم المقطع
 * والحجم الكلي، وبعده رقم كل مقطع خلص. الحجم الكلي جزء من الهوية: لو
 * اتغيّر (فيديو مختلف، أو السيرفر رجّع حجم تاني)، الدفتر بيتلغى والتنزيل
 * بيبدأ من الأول بدل ما نبني على أرقام مش بتاعت نفس الملف.
 */
internal class ChunkLedger(
    private val sidecar: File,
    val chunkSize: Long,
    val total: Long,
) {
    private val done = LinkedHashSet<Int>()
    private var dirty = false

    init {
        read()
    }

    private fun read() {
        if (!sidecar.isFile) return
        try {
            val lines = sidecar.readLines()
            val header = lines.firstOrNull()?.trim()?.split(" ") ?: return
            if (header.size != 3 || header[0] != VERSION) return
            if (header[1].toLongOrNull() != chunkSize) return
            if (header[2].toLongOrNull() != total) return
            for (line in lines.drop(1)) {
                val index = line.trim().toIntOrNull() ?: continue
                if (index >= 0 && index < chunkCount()) done.add(index)
            }
        } catch (_: Throwable) {
            // دفتر مش مقروء: بنبدأ من الأول، مفيش ضرر.
            done.clear()
        }
    }

    fun chunkCount(): Int = ((total + chunkSize - 1) / chunkSize).toInt().coerceAtLeast(1)

    fun isDone(index: Int): Boolean = done.contains(index)

    /** عدد البايتات المكتملة من الدفتر: بيتحسب في التقدّم زي المنزّل. */
    fun doneBytes(): Long {
        var bytes = 0L
        for (index in done) {
            val start = index.toLong() * chunkSize
            val end = minOf(total - 1, start + chunkSize - 1)
            if (end >= start) bytes += end - start + 1
        }
        return bytes.coerceAtMost(total)
    }

    fun markDone(index: Int) {
        if (done.add(index)) {
            dirty = true
            save()
        }
    }

    fun save() {
        if (!dirty) return
        try {
            val text = buildString {
                append(VERSION).append(' ').append(chunkSize).append(' ').append(total).append('\n')
                for (index in done.sorted()) append(index).append('\n')
            }
            sidecar.writeText(text)
            dirty = false
        } catch (_: Throwable) {
            // مش قادر أكتب الدفتر: التنزيل بيكمّل، وبس نفقد الاستكمال.
        }
    }

    /** التنزيل خلص: الدفتر ماله لزمة. */
    fun clear() {
        done.clear()
        dirty = false
        try {
            sidecar.delete()
        } catch (_: Throwable) {
        }
    }

    companion object {
        private const val VERSION = "chunks1"

        /** دفتر ملف معيّن، أو دفتر جديد لو الملف مش موجود أو مش متوافق. */
        fun forFile(file: File, chunkSize: Long, total: Long): ChunkLedger =
            ChunkLedger(File(file.parentFile, file.name + ".chunks"), chunkSize, total)
    }
}
