package com.safi.safi_app

/// سياسة عملاء يوتيوب: مين المفضّل ومين البديل.
///
/// يوتيوب بيطلب PO Token لطلبات الفيديو من عميل `web`، ومابيطلبهوش من
/// `android_vr` ولا `tv` (PO Token Guide، جدول العملاء). يعني الرابط اللي
/// جاي من web أقل ثقة: ممكن يرجّع 403 وقت التشغيل بعد استخراج ناجح.
/// الدوال هنا صافية عشان تتختبر من غير أندرويد ومن غير شبكة.
internal object ClientPolicy {
    const val TIER_PREFERRED = "preferred"
    const val TIER_FALLBACK = "fallback"

    /// عيلة web: web، web_safari، web_embedded، web_music، web_creator.
    fun isWebSourced(clientSet: String): Boolean =
        clientSet.lowercase().split(",").any { it.trim().startsWith("web") }

    fun tierOf(clientSet: String): String =
        if (isWebSourced(clientSet)) TIER_FALLBACK else TIER_PREFERRED

    /// مجموعة العملاء اللي تتطلبها إعادة الاستخراج بعد 403 وقت التشغيل:
    /// لو الرابط كان من web، البديل هو القايمة المفضّلة، والعكس.
    fun alternativeFor(clientSet: String, preferred: String, fallback: String): String =
        if (isWebSourced(clientSet)) preferred else fallback
}
