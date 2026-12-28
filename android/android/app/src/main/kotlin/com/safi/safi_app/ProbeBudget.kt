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
    ///
    /// ١٦ مش ٢٠: لازم يفضل في السقف متسع لمحاولة تانية كاملة، لأن المستخدم
    /// طلب إن التطبيق يستنفد خياراته قبل ما يقول «يوتيوب رفض الطلب».
    const val FIRST_MS = 16_000L

    /// المحاولة التانية بالإعداد الافتراضي (من غير قايمة عملاء).
    const val FALLBACK_MS = 12_000L

    /// أقل وقت مفيد لمحاولة تانية. أقل من كده مش محاولة، ده استعجال.
    const val MIN_USEFUL_MS = 5_000L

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

    /// محاولة تانية ليها معنى؟ أي فشل، طالما باقي في السقف وقت مفيد.
    ///
    /// قبل كده الفشل البطيء (١٢ ثانية أو أكتر) كان بيمنع المحاولة التانية،
    /// فالتطبيق كان بيقول «يوتيوب رفض الطلب» وهو لسه ماجرّبش الإعداد
    /// الافتراضي أصلًا. الخيارات بتتستنفد الأول، والسقف هو اللي بيوقف.
    fun shouldRetry(failed: Boolean, elapsedMs: Long, totalMs: Long = TOTAL_MS): Boolean {
        if (!failed) return false
        return fallbackBudget(elapsedMs, totalMs) >= MIN_USEFUL_MS
    }

    /// سقف الفحص لازم يبقى أقل من مؤقت الشيت، وإلا الشيت بيستسلم قبل المحرك.
    fun fitsInSheet(totalMs: Long = TOTAL_MS, sheetMs: Long = SHEET_MS): Boolean = totalMs < sheetMs
}
