package com.safi.safi_app

/// تقدّم المحرك (yt-dlp) من سطر واحد، والنسبة المركّبة لمسارين.
///
/// ليه: youtubedl-android بيبعت نسبة الملف الحالي لوحده في [progress]. لما
/// التنزيل بينتقل من الفيديو للصوت النسبة بترجع صفر، والسقف المونوتوني في
/// الواجهة بيمسكها عند الرقم القديم، فالنتيجة: الصف بيقف شوية وبعدها بيقفز
/// لـ٩٩. والسطر اللي المحرك بيكتبه فيه الحجم والسرعة والوقت، فبنقراه بدل
/// ما نرميه.
internal object EngineProgress {
    data class Sample(
        val fraction: Double,
        val totalBytes: Long,
        val doneBytes: Long,
        val speed: Double,
        val etaSeconds: Int,
    )

    private val fractionPattern = Regex("""(\d{1,3}(?:\.\d+)?)%""")
    private val totalPattern = Regex("""of\s+~?\s*([\d.]+)\s*(B|KiB|MiB|GiB|TiB)""")
    private val speedPattern = Regex("""at\s+([\d.]+)\s*(B|KiB|MiB|GiB|TiB)/s""")
    private val etaPattern = Regex("""ETA\s+(\d+):(\d+)""")

    /// الحجم بالبايت للوحدة اللي بيكتبها yt-dlp.
    fun unit(text: String): Long = when (text) {
        "KiB" -> 1024L
        "MiB" -> 1024L * 1024L
        "GiB" -> 1024L * 1024L * 1024L
        "TiB" -> 1024L * 1024L * 1024L * 1024L
        else -> 1L
    }

    /// بيرجّع null لو السطر مافيهوش أي رقم نسبة ولا إجمالي.
    fun parse(line: String, fallbackFraction: Float): Sample? {
        val percent = fractionPattern.find(line)?.groupValues?.get(1)?.toDoubleOrNull()
        val fraction = (percent?.div(100.0) ?: fallbackFraction.toDouble())
            .coerceIn(0.0, 1.0)
        if (percent == null && fallbackFraction <= 0f) return null
        val total = totalPattern.find(line)?.let {
            (it.groupValues[1].toDoubleOrNull() ?: 0.0) * unit(it.groupValues[2])
        }?.toLong() ?: 0L
        val speed = speedPattern.find(line)?.let {
            (it.groupValues[1].toDoubleOrNull() ?: 0.0) * unit(it.groupValues[2])
        } ?: 0.0
        val etaSeconds = etaPattern.find(line)?.let {
            (it.groupValues[1].toIntOrNull() ?: 0) * 60 + (it.groupValues[2].toIntOrNull() ?: 0)
        } ?: -1
        // البايتات من الحجم والنسبة لما الحجم معروف. لما مايكونش، السطر
        // نفسه (الحجم والسرعة) هو اللي بيتعرض في الواجهة.
        val done = if (total > 0) (total * fraction).toLong() else 0L
        return Sample(fraction, total, done, speed, etaSeconds)
    }
}

/// نسبة مركّبة صاعدة لتنزيل من مسار واحد أو مسارين (فيديو + صوت).
///
/// المشكلة اللي الكلاس ده بيحلها: نسبة المحرك بترجع صفر لما المسار بيتغيّر،
/// والسقف المونوتوني في الواجهة بيمسكها عند الرقم القديم فيقف الشريط، وبعدين
/// يقفز لـ٩٩ عند النهاية.
///
/// الحل: حدود محفوظة لكل مسار. مسار واحد: ٠..٩٩. مسارين: الأول ٠..٨٥
/// والتاني ٨٥..٩٩. مسار لسه فيه مسار جاي **مايوصلش ٩٩ أبدًا**، حتى لو
/// إجمالي المسار الحالي هو اللي معروف بس (الحالة اللي كانت بتخلي الفيديو
/// يخلص على ١٠٠% ويتحسب ٩٩ ويقف هناك طول الصوت).
internal class EngineProgressTrack(private val expectedStreams: Int = 1) {
    private val streams = expectedStreams.coerceAtLeast(1)
    private var index = 0
    private var bestFraction = 0.0
    private var currentTotal = 0L
    private var started = false

    /// بداية الشريط للمسار [i].
    private fun bandStart(i: Int): Double =
        if (streams <= 1) 0.0 else SHARED_BAND * i / (streams - 1)

    /// نهاية الشريط للمسار [i]: آخر مسار بياخد لحد ٩٩.
    private fun bandEnd(i: Int): Double =
        if (streams <= 1) 99.0 else if (i >= streams - 1) 99.0 else SHARED_BAND * (i + 1) / (streams - 1)

    /// نسبة ٠..٩٩ من عيّنة واحدة.
    fun update(sample: EngineProgress.Sample): Double {
        // مسار جديد بدأ: النسبة نزلت بشكل واضح عن اللي وصلناه.
        if (started && index + 1 < streams && sample.fraction + 0.05 < bestFraction) {
            index++
            bestFraction = 0.0
            currentTotal = 0L
        }
        started = true
        if (sample.totalBytes > 0) currentTotal = sample.totalBytes
        if (sample.fraction > bestFraction) bestFraction = sample.fraction
        val start = bandStart(index)
        val end = bandEnd(index)
        // النسبة جوّه حدوده المسار، من بايتات حقيقية. المسار الحالي
        // مايتعداش نهايته، فالشريط مايوصلش ٩٩ وفيه مسار لسه ما اشتغلش.
        val percent = start + bestFraction * (end - start)
        return percent.coerceIn(0.0, 99.0)
    }

    companion object {
        /// آخر نسبة بيوصلها كل مسار قبل الأخير. الباقي (١٤ نقطة) محجوز
        /// للمسار الأخير، والـ٩٩ نفسها للنشر.
        private const val SHARED_BAND = 85.0
    }
}
