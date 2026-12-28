package com.safi.safi_app

/// حساب ميزانيات الفحص كدوال صافية: تتختبر من غير أندرويد ومن غير محرك.
///
/// المشكلة اللي الدوال دي بتحلها: الثوابت كانت مكتوبة في مكان الاستخدام،
/// و`probeFirstBudgetMs` كان معرّف ومش مستخدم — المحاولة الأولى كانت بتاخد
/// سقف الفحص كله (٢٨ ثانية)، والمحاولة التانية بعدها ١٤ ثانية زيادة من غير
/// أي حد أعلى. النتيجة: الفحص ممكن يعدّي مؤقت شيت الجودة (٤٥ ثانية) والشيت
/// يستسلم قبل المحرك.
internal object ProbeBudget {
    /// سقف الفحص كله (المحاولة الأولى + التانية).
    const val TOTAL_MS = 28_000L

    /// المحاولة الأولى: قايمة عملاء المحرك جوه عملية واحدة.
    const val FIRST_MS = 20_000L

    /// المحاولة التانية بالإعداد الافتراضي، وبس لو الأولى فشلت بسرعة.
    const val FALLBACK_MS = 14_000L

    /// فشل أبطأ من كده معناه إن المشكلة في الشبكة أو الحجب مش في العميل،
    /// فمحاولة تانية مش هتفرق غير إنها تاكل وقت المستخدم.
    const val SLOW_FAILURE_MS = 12_000L

    /// مؤقت شيت الجودة (format_sheet.dart).
    const val SHEET_MS = 45_000L

    /// المحاولة الأولى ماتاخدش أكتر من سقف الفحص.
    fun firstBudget(totalMs: Long = TOTAL_MS): Long = minOf(FIRST_MS, totalMs)

    /// ميزانية المحاولة التانية: ماتعدّيش اللي فاضل من السقف.
    fun fallbackBudget(elapsedMs: Long, totalMs: Long = TOTAL_MS): Long {
        val left = totalMs - elapsedMs
        if (left <= 0L) return 0L
        return minOf(FALLBACK_MS, left)
    }

    /// محاولة تانية ليها معنى؟ فشل سريع وباقي وقت في السقف.
    fun shouldRetry(failed: Boolean, elapsedMs: Long, totalMs: Long = TOTAL_MS): Boolean {
        if (!failed) return false
        if (elapsedMs >= SLOW_FAILURE_MS) return false
        return fallbackBudget(elapsedMs, totalMs) > 0L
    }

    /// سقف الفحص لازم يبقى أقل من مؤقت الشيت، وإلا الشيت بيستسلم قبل المحرك.
    fun fitsInSheet(totalMs: Long = TOTAL_MS, sheetMs: Long = SHEET_MS): Boolean = totalMs < sheetMs
}
