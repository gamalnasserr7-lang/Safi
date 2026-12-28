package com.safi.safi_app

import android.os.SystemClock

/**
 * أثر التشغيل على الساعة الأصلية (elapsedRealtimeNanos).
 *
 * ليه ساعة تانية؟ ساعة Dart (Stopwatch) مونوتونيك برضه، بس مابتقيسش الوقت
 * اللي التطبيق بيقضيه وهو مش شغّال أو وهو بينتظر الـengine في ثريد تاني.
 * السطور دي بتتقارن بسطور Dart بنفس trace id عشان يبان الفرق.
 *
 * الصيغة زي Dart بالظبط:
 * SAFI_PLAY trace=<id> event=<EVENT> elapsed_ms=<n> thread=<name> key=value
 *
 * ممنوع أي رابط أو كوكي أو توكن يدخل هنا: بناخد أسماء مراحل وأرقام بس.
 */
object PlayTraceNative {
    private const val MAX_LINES = 800
    private val lock = Any()
    private var traceId: String = "-"
    private var startNs: Long = 0L
    private val lines = ArrayList<String>()
    private var dropped = 0

    /** بيبدأ أثر جديد بنفس المعرّف اللي Dart بعته. */
    fun begin(id: String) {
        synchronized(lock) {
            traceId = sanitize(id).ifEmpty { "-" }
            startNs = SystemClock.elapsedRealtimeNanos()
            lines.clear()
            appendLocked("PLAY_TAP", mapOf("source" to "native_begin"))
        }
    }

    /** سطر واحد. أي استثناء هنا مابيطلعش للكولر: الأثر مش جزء من التشغيل. */
    fun mark(event: String, fields: Map<String, String> = emptyMap()) {
        try {
            synchronized(lock) {
                if (startNs == 0L) {
                    startNs = SystemClock.elapsedRealtimeNanos()
                }
                appendLocked(event, fields)
            }
        } catch (t: Throwable) {
            // متعمّد: القياس مايكسرش التشغيل.
        }
    }

    /// سطر جاهز من Dart بنفس الصيغة. بيتضاف زي ما هو (بعد تنضيف)، عشان
    /// سطور Dart وسطور Kotlin يطلعوا في تقرير واحد بنفس الـtrace.
    fun appendRaw(line: String) {
        try {
            synchronized(lock) {
                if (startNs == 0L) startNs = SystemClock.elapsedRealtimeNanos()
                if (lines.size >= MAX_LINES) {
                    dropped++
                    return
                }
                lines.add(sanitize(line))
            }
        } catch (t: Throwable) {
            // متعمّد: القياس مايكسرش التشغيل.
        }
    }

    fun text(): String = synchronized(lock) {
        val body = lines.joinToString("\n")
        if (dropped == 0) body else body + "\n(truncated: " + dropped + " more lines)"
    }

    fun clear() {
        synchronized(lock) {
            lines.clear()
            dropped = 0
            traceId = "-"
            startNs = 0L
        }
    }

    private fun appendLocked(event: String, fields: Map<String, String>) {
        if (lines.size >= MAX_LINES) {
            dropped++
            return
        }
        val elapsedMs = (SystemClock.elapsedRealtimeNanos() - startNs) / 1_000_000L
        val builder = StringBuilder()
        builder.append("SAFI_PLAY trace=").append(traceId)
        builder.append(" event=").append(sanitize(event))
        builder.append(" elapsed_ms=").append(elapsedMs)
        builder.append(" thread=").append(sanitize(Thread.currentThread().name))
        for ((key, value) in fields) {
            builder.append(' ').append(sanitize(key)).append('=').append(sanitize(value))
        }
        lines.add(builder.toString())
    }

    /** مسافة أو = في القيمة بتكسر الصيغة، فبتتحوّل لـ_ */
    private fun sanitize(raw: String?): String {
        if (raw == null) return "-"
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return "-"
        val out = StringBuilder(trimmed.length)
        for (ch in trimmed) {
            when {
                ch == ' ' || ch == '=' || ch == '\n' || ch == '\r' || ch == '\t' -> out.append('_')
                else -> out.append(ch)
            }
        }
        return out.toString()
    }
}
