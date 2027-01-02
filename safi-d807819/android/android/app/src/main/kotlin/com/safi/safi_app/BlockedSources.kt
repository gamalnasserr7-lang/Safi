package com.safi.safi_app

import java.net.URI

/// المواقع اللي التطبيق بيرفض ينزّل منها.
///
/// قائمة أسماء نطاقات بس، زي اللي في الديسكتوب (`desktop/electron/blocked-sources.cjs`).
/// التطبيق مابيفحصش محتوى الفيديو ولا بيسأل أي سيرفر عن الرابط، هو بيرفض
/// نطاقات معروفة وخلاص. النطاق الفرعي بيتحجب مع الأصل: pornhub.com بيغطي
/// m.pornhub.com.
object BlockedSources {

    val domains: List<String> = listOf(
        "pornhub.com",
        "xvideos.com",
        "xnxx.com",
        "xhamster.com",
        "xhamster2.com",
        "redtube.com",
        "youporn.com",
        "spankbang.com",
        "beeg.com",
        "txxx.com",
        "hclips.com",
        "tube8.com",
        "porntrex.com",
        "motherless.com",
        "eporner.com",
        "sex.com",
        "brazzers.com",
        "realitykings.com",
        "bangbros.com",
        "naughtyamerica.com",
        "chaturbate.com",
        "stripchat.com",
        "livejasmin.com",
        "cam4.com",
        "bongacams.com",
        "onlyfans.com",
        "fansly.com",
        "manyvids.com",
    )

    const val REFUSAL_MESSAGE = "الموقع ده مش مسموح في صافي. التطبيق بيرفض مواقع معروفة بس، ومابيفحصش محتوى الفيديو."

    fun hostOf(rawUrl: String?): String {
        return try {
            URI(rawUrl?.trim().orEmpty()).host?.lowercase()?.trimEnd('.') ?: ""
        } catch (error: Throwable) {
            ""
        }
    }

    fun isBlockedHost(host: String): Boolean {
        if (host.isEmpty()) return false
        return domains.any { domain -> host == domain || host.endsWith(".$domain") }
    }

    /// بيرجّع النطاق اللي اتمسك، أو null لو الرابط مسموح.
    fun blockedDomain(rawUrl: String?): String? {
        val host = hostOf(rawUrl)
        if (!isBlockedHost(host)) return null
        return domains.firstOrNull { domain -> host == domain || host.endsWith(".$domain") }
    }
}
