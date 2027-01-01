package com.safi.safi_app

/// قرار «أي عميل يوتيوب نثبّت بيه المحرك».
///
/// القرار ده لوحده كان سبب فشل كل تنزيل: التطبيق كان بيثبّت المحرك على نفس
/// العميل اللي المسار السريع استخدمه، ويوتيوب حطّت `ios` على تجربة SABR —
/// بترجّع قوايم جودات من غير أي رابط تحميل. النتيجة: «Requested format is
/// not available» والملف مش موجود أصلًا.
///
/// عشان كده القرار بقى هنا: دالة صغيرة على نصوص، تتختبر من غير جهاز ومن
/// غير شبكة (android/app/src/test/.../YoutubeClientRoutingTest.kt).
object YoutubeClientRouting {
    /// عملاء بقوا SABR-only: أي تثبيت عليهم بيرجّع قوايم من غير روابط.
    val sabrOnly: Set<String> = setOf("ios", "ios_music")

    /// السلسلة الاحتياطية: عملاء لسه بيرجّعوا روابط https مباشرة.
    const val fallbackChain: String = "android_vr,tv"

    /// العميل اللي بيتثبّت للمحرك. `null` يعني «من غير تثبيت».
    ///
    /// أي عميل SABR-only بيتحوّل للسلسلة الاحتياطية — مش بيتساب زي ما هو
    /// ومش بيتشال (من غير تثبيت المحرك بيرجع لعميله الافتراضي اللي ممكن
    /// يكون هو نفسه).
    fun pinnedClient(clientLabel: String): String? {
        val label = clientLabel.trim()
        if (label.isEmpty()) return null
        val lower = label.lowercase()
        if (sabrOnly.contains(lower)) return fallbackChain
        // سلسلة فيها عميل SABR جوه قايمة مفصولة بفواصل: بتتنضّف كلها.
        if (lower.contains(',')) {
            val cleaned = label
                .split(',')
                .map { it.trim() }
                .filter { it.isNotEmpty() && !sabrOnly.contains(it.lowercase()) }
            return if (cleaned.isEmpty()) fallbackChain else cleaned.joinToString(",")
        }
        return label
    }

    /// إعادة المحاولة مرة واحدة بس، وبس لما يكون فيه عميل مثبّت والمحرك فشل.
    fun shouldRetryOnce(
        retried: Boolean,
        clientLabel: String,
        exitCode: Int,
    ): Boolean = !retried && exitCode != 0 && clientLabel.isNotBlank()
}
