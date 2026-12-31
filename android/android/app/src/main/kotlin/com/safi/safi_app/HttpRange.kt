package com.safi.safi_app

/// قراءة Content-Range بهدوء.
///
/// الصيغة القياسية "bytes 100-199/2000"، وفيه منها "bytes 100-199/*" (الحجم
/// مش معروف) و"bytes */2000" (رد 416). الحروف ممكن تيجي capital، والمسافات
/// حوالين الشرطة بتزيد، وسيرفرات يوتيوب مش دايمًا بتلتزم بالشكل بالظبط. أي
/// شكل غير مفهوم بيرجّع null بدل ما يرمي استثناء في نص التنزيل — الرمي كان
/// بيوقف المقطع كله بدل ما يخلّي المسار السريع ينسحب ويسيب المحرك يكمّل.
internal object HttpRange {
    data class Spec(val start: Long?, val end: Long?, val total: Long?)

    private val pattern = Regex(
        "^\\s*bytes\\s+(?:(\\d+)\\s*-\\s*(\\d*)|\\*)\\s*/\\s*(\\d+|\\*)\\s*$",
        RegexOption.IGNORE_CASE,
    )

    fun parse(header: String?): Spec? {
        val text = header ?: return null
        val match = pattern.find(text) ?: return null
        val start = match.groupValues[1].toLongOrNull()
        val end = match.groupValues[2].toLongOrNull()
        val total = match.groupValues[3].toLongOrNull()
        if (start != null && end != null && end < start) return null
        return Spec(start, end, total)
    }

    /// هل الرد بيبدأ من نفس البايت اللي طلبناه؟
    fun startsAt(header: String?, expectedStart: Long): Boolean =
        parse(header)?.start == expectedStart

    /// الحجم الكلي من نفس الهيدر (طلب بايت واحد بيرجّعه كامل).
    fun totalOf(header: String?): Long? = parse(header)?.total
}
