package com.safi.safi_app

/**
 * تنضيف الروابط قبل ما تتكتب في تقرير بيتصدّر أو بيتشارك.
 *
 * التقرير بيطلع من التطبيق لبره (ملف أو نص مشارك)، وأي رابط فيه ممكن يكون
 * موقّع: `?expire=...&sig=...` أو باراميتر تتبّع. بنسيب الجزء اللي بيفيد في
 * التشخيص (المخطط والمضيف والمسار وقيمة v/itag) وباقي الاستعلام بيتشال.
 *
 * اللي بيتشال بالظبط: كل قيم الاستعلام ماعدا v وitag، وأي `user:pass@` في
 * الرابط، وأي هيدرز توكينز مابنكتبهاش أصلًا.
 */
object Redact {
    private val urlPattern = Regex("https?://[^\\s\"'<>]+")
    // هيدرز حساسة لو ظهرت في أمر أو رسالة: القيمة بتتشال كلها.
    private val secretPattern =
        Regex("(?i)(cookie|authorization|bearer|set-cookie|x-api-key)(\\s*[:=]\\s*)(\\S+)")

    /** رابط واحد: من غير استعلام حسّاس. */
    fun url(raw: String?): String {
        if (raw.isNullOrBlank()) return "-"
        val trimmed = raw.trim()
        val schemeEnd = trimmed.indexOf("://")
        if (schemeEnd <= 0) return trimmed
        val scheme = trimmed.substring(0, schemeEnd)
        val rest = trimmed.substring(schemeEnd + 3)
        val queryStart = rest.indexOf('?')
        val hashStart = rest.indexOf('#')
        var pathEnd = rest.length
        if (queryStart >= 0 && queryStart < pathEnd) pathEnd = queryStart
        if (hashStart >= 0 && hashStart < pathEnd) pathEnd = hashStart
        val authorityAndPath = rest.substring(0, pathEnd)
        // من غير user:pass@
        val at = authorityAndPath.indexOf('@')
        val clean = if (at >= 0 && at < authorityAndPath.indexOf('/').let { if (it < 0) authorityAndPath.length else it }) {
            authorityAndPath.substring(at + 1)
        } else {
            authorityAndPath
        }
        val kept = if (queryStart >= 0) keepSafeParams(rest.substring(queryStart + 1)) else ""
        return if (kept.isEmpty()) "$scheme://$clean" else "$scheme://$clean?$kept"
    }

    /** أي نص فيه روابط (أمر yt-dlp، مخرجات المحرك، رسالة خطأ). */
    fun text(raw: String?): String {
        if (raw.isNullOrEmpty()) return raw ?: ""
        // مسار سريع: أغلب السطور مفيهاش روابط أصلًا.
        var out = if (raw.contains("://")) urlPattern.replace(raw) { match -> url(match.value) } else raw
        out = secretPattern.replace(out) { match ->
            match.groupValues[1] + match.groupValues[2] + "<redacted>"
        }
        return out
    }

    private fun keepSafeParams(query: String): String {
        val kept = ArrayList<String>()
        for (pair in query.split('&')) {
            val name = pair.substringBefore('=')
            if (name == "v" || name == "itag") {
                val value = pair.substringAfter('=', "")
                if (value.isNotEmpty() && value.length <= 32) kept.add("$name=$value")
            }
        }
        return kept.joinToString("&")
    }
}
