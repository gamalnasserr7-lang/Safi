package com.safi.safi_app

/// تصنيف فشل التنزيل بعد ما الاستخراج نجح.
///
/// ليه ده مهم: الليلة كلها ضاعت لأن «التنزيل فشل» كانت جملة واحدة. لو
/// الاستخراج رجع جودات وبعدها الجلب نفسه اترفض، دي مش نفس مشكلة المحرك،
/// ودي مش مشكلة شبكة: دي سياسة PO Token على روابط الميديا. لازم تبان بسطر
/// مميز عشان تتقرا في جملة واحدة.
internal object DownloadFailure {
    const val TOKEN_BLOCKED = "DOWNLOAD_TOKEN_BLOCKED"
    const val NETWORK = "DOWNLOAD_NETWORK"
    const val MERGE = "DOWNLOAD_MERGE_FAILED"
    const val UNAVAILABLE = "DOWNLOAD_UNAVAILABLE"
    const val OTHER = "DOWNLOAD_OTHER"

    /// هل الخطأ شكله رفض من يوتيوب لرابط الميديا (توكن/403/410)؟
    fun isTokenBlocked(message: String): Boolean {
        val text = message.lowercase()
        fun has(vararg needles: String) = needles.any { text.contains(it) }
        if (has("po_token", "po token", "potoken", "missing po")) return true
        // 403 على الجلب نفسه بعد استخراج ناجح = رفض للميديا، مش رفض للصفحة.
        if (has("http error 403", "403: forbidden", "403 forbidden")) return true
        if (has("http error 410", "410: gone", "expired")) return true
        return false
    }

    fun classify(message: String): String {
        val text = message.lowercase()
        fun has(vararg needles: String) = needles.any { text.contains(it) }
        return when {
            isTokenBlocked(message) -> TOKEN_BLOCKED
            has("broken pipe", "connection reset", "timed out", "timeout", "network is unreachable") -> NETWORK
            has("ffmpeg", "merge", "merging", "postprocessing") -> MERGE
            has("private video", "video unavailable", "members-only", "not available in your country") -> UNAVAILABLE
            else -> OTHER
        }
    }

    /// سطر واحد للتقرير: التصنيف ومعاه السبب المختصر.
    fun describe(message: String): String = classify(message) + " :: " + message.take(160)
}
