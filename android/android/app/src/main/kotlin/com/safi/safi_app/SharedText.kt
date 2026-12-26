package com.safi.safi_app

/// استخراج أول رابط من نص مشترك.
///
/// يوتيوب وتيك توك بيبعتوا عنوان الفيديو وبعده الرابط، فمش كفاية ناخد النص
/// كله. الدالة دي من غير أي اعتماد على أندرويد عشان تتختبر على JVM.
object SharedText {

    private val URL_PATTERN = Regex("https?://[^\\s\"'<>]+", RegexOption.IGNORE_CASE)

    /// أول رابط http أو https في النص، من غير علامات ترقيم في الآخر.
    fun firstUrl(text: String?): String? {
        val raw = text?.trim()
        if (raw.isNullOrEmpty()) return null
        val match = URL_PATTERN.find(raw) ?: return null
        return match.value.trimEnd('.', ',', ')', ']', '}', '>', '"', '\'', '،', '؛')
    }
}
