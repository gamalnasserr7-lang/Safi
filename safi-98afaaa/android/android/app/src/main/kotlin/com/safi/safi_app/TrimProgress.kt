package com.safi.safi_app

/// قراءة ملف تقدّم ffmpeg بهدوء، وقرار «المدة طلعت صح؟».
///
/// ffmpeg بيكتب `out_time_us=N/A` في أول التشغيل قبل ما يبدأ يعدّي، و`N/A`
/// دي مش رقم. وكمان `out_time_ms` في الحقيقة ميكروثانية (اسم قديم)، فالاتنين
/// بيتقراوا بنفس الوحدة. أي قيمة مش رقم أو أقل من أو يساوي صفر بترجّع null،
/// والقارئ بيكمّل بدل ما يرمي.
internal object TrimProgress {
    private val line = Regex("out_time_(?:us|ms)=(-?\\d+)")

    /// آخر قيمة ميكروثانية في نص ملف التقدّم، أو null.
    fun parseMicros(text: String): Long? {
        val micros = line.findAll(text)
            .lastOrNull()
            ?.groupValues
            ?.get(1)
            ?.toLongOrNull()
            ?: return null
        return if (micros > 0L) micros else null
    }

    /// نسبة 0..99 لقص مطلوب [targetSeconds] ثانية.
    ///
    /// السقف 99 مقصود: ١٠٠ معناها «خلص»، والصف بيوصله الرقم ده من مسار
    /// النشر بعد ما الملف يتكتب فعلًا.
    fun percent(micros: Long, targetSeconds: Int): Double? {
        if (targetSeconds <= 0 || micros <= 0L) return null
        return ((micros / 1_000_000.0) / targetSeconds.toDouble() * 99.0)
            .coerceIn(0.0, 99.0)
    }

    /// المدة اللي طلعت قريبة من المطلوب؟
    ///
    /// [actualSeconds] بـnull معناها إن الـprobe نفسه فشل، وساعتها مفيش
    /// دليل على إن الملف غلط، فبنقبل بدل ما نفشل قص سليم.
    fun durationLooksRight(
        actualSeconds: Int?,
        expectedSeconds: Int,
        toleranceSeconds: Int,
    ): Boolean {
        if (actualSeconds == null) return true
        return kotlin.math.abs(actualSeconds - expectedSeconds) <= toleranceSeconds
    }
}
