package com.safi.safi_app

/// تصنيف فشل الفحص: نوع واحد بيتبعت للواجهة، والواجهة بتختار الجملة.
///
/// قبل كده كل فشل كان بيوصل كـ«PROBE_FAILED» وبس، فالواجهة كانت بتقول
/// «الاتصال بطيء أو محجوب» لفيديو يوتيوب رفضه، ولفيديو رد مفيهوش جودات.
/// الدوال هنا صافية عشان تتختبر من غير أندرويد.
///
/// التصنيف بيتفرّع تلات مستويات:
///  ١) النوع ([kindOf]): أضيق وصف للفشل.
///  ٢) الفئة ([categoryOf]): شبكة / رفض من يوتيوب / توكن / تحليل / محتوى.
///     دي اللي بتتكتب في سجل التشخيص، وهي اللي بتقول للمستخدم ولينا
///     «المشكلة شبكة ولا يوتيوب رافض ولا توكن ناقص».
///  ٣) قرار المحاولة التانية ([retryCanHelp]): هل في دليل إن إعادة المحاولة
///     بإعداد تاني ممكن تصلّح؟ من غير الدليل ده بنكرر طلب على الفاضي.
internal object ProbeFailure {
    const val NO_NETWORK = "NO_NETWORK"
    const val DNS = "DNS"
    const val TIMEOUT = "TIMEOUT"
    const val REJECTED = "REJECTED"
    const val LOGIN_REQUIRED = "LOGIN_REQUIRED"
    const val PO_TOKEN = "PO_TOKEN"
    const val HTTP_403 = "HTTP_403"
    const val HTTP_429 = "HTTP_429"
    const val HTTP_5XX = "HTTP_5XX"
    const val THROTTLED = "THROTTLED"
    const val NO_FORMATS = "NO_FORMATS"
    const val UNAVAILABLE = "UNAVAILABLE"
    const val PARSE = "PARSE"
    const val ENGINE = "ENGINE"

    const val CATEGORY_NETWORK = "network"
    const val CATEGORY_REJECTION = "rejection"
    const val CATEGORY_TOKEN = "token"
    const val CATEGORY_PARSING = "parsing"
    const val CATEGORY_CONTENT = "content"
    const val CATEGORY_ENGINE = "engine"

    fun kindOf(raw: String): String {
        val text = raw.lowercase()
        fun has(vararg needles: String) = needles.any { text.contains(it) }
        return when {
            // التوكن الأول: رسالة yt-dlp بتبان صريحة، ولازم ماتتحسبش «حجب».
            has(
                "po_token",
                "po token",
                "potoken",
                "missing po",
                "pot: ",
                "gvs po",
            ) -> PO_TOKEN
            // تسجيل الدخول مطلوب: رسالة صريحة من يوتيوب، مش فيديو خاص.
            has(
                "login_required",
                "login required",
                "requires authentication",
                "sign in to continue",
                "sign in to confirm your age",
            ) -> LOGIN_REQUIRED
            // التحقق/الحجب (نص يوتيوب بيقول «Sign in to confirm you're not a bot»).
            has("sign in to confirm", "captcha", "confirm you're not a bot", "not a bot") ->
                REJECTED
            // 429 و5xx قبل 403: «HTTP Error 503» مش «forbidden».
            has("http error 429", "too many requests") -> HTTP_429
            has(
                "http error 500",
                "http error 502",
                "http error 503",
                "http error 504",
                "internal server error",
                "service unavailable",
                "bad gateway",
                "gateway timeout",
            ) -> HTTP_5XX
            has("throttl", "rate limit", "rate-limit") -> THROTTLED
            has("http error 403", "403: forbidden", "403 forbidden", "forbidden") -> HTTP_403
            // DNS: الشبكة موجودة والاسم مش بيتحل — مش نفس «مفيش شبكة».
            has(
                "unable to resolve host",
                "getaddrinfo",
                "name or service not known",
                "nodename nor servname",
                "temporary failure in name resolution",
                "no address associated",
                "dns",
            ) -> DNS
            has("timed out", "timeout", "أخد وقت", "وقت أطول") -> TIMEOUT
            has(
                "unsupported url",
                "is not a valid url",
                "no video formats found",
                "unable to extract",
                "no formats",
            ) -> NO_FORMATS
            has(
                "private video",
                "video unavailable",
                "members-only",
                "age-restricted",
                "not available in your country",
                "has been removed",
            ) -> UNAVAILABLE
            // أخطاء تحليل الرد نفسها (مش أي كلمة «unexpected» في رسالة).
            has("jsondecodeerror", "json.decoder", "expecting value", "malformed", "failed to parse") ->
                PARSE
            has(
                "no internet",
                "network is unreachable",
                "network unreachable",
                "connection refused",
                "connection reset",
                "connection aborted",
                "connection",
                "socket",
            ) -> NO_NETWORK
            else -> ENGINE
        }
    }

    /// الفئة اللي بتتكتب في سجل التشخيص: شبكة، رفض، توكن، تحليل، محتوى، محرك.
    fun categoryOf(kind: String): String = when (kind) {
        NO_NETWORK, DNS, TIMEOUT, THROTTLED -> CATEGORY_NETWORK
        HTTP_403, HTTP_429, HTTP_5XX, REJECTED, LOGIN_REQUIRED -> CATEGORY_REJECTION
        PO_TOKEN -> CATEGORY_TOKEN
        PARSE -> CATEGORY_PARSING
        NO_FORMATS, UNAVAILABLE -> CATEGORY_CONTENT
        else -> CATEGORY_ENGINE
    }

    /// هل محاولة تانية بإعداد مختلف ليها سبب؟
    ///
    /// لأ في الحالات اللي مش من المحرك أصلًا: الشبكة مقطوعة أو الاسم مش بيتحل،
    /// ويوتيوب بيرفض الطلب أو بيعمل throttle أو طالب توكن — كل دول بيحصلوا
    /// قبل ما العميل يفرق، فتغيير العميل مش هيصلّحهم وبيزوّد طلبات على يوتيوب.
    /// أي حالة تانية (مهلة، 403، 5xx، جودات ناقصة، تحليل، محرك) ممكن تكون
    /// خاصة بالعميل، فالمحاولة التانية ليها معنى.
    fun retryCanHelp(kind: String): Boolean = when (kind) {
        NO_NETWORK, DNS, HTTP_429, THROTTLED, REJECTED, LOGIN_REQUIRED, PO_TOKEN -> false
        else -> true
    }

    /// سطر واحد مختصر للسجل: النوع والفئة مع بعض.
    fun describe(kind: String): String = kind.lowercase() + "/" + categoryOf(kind)
}

/// فشل من المحرك بنوعه المعروف من ساعتها.
///
/// ليه: `resolveFast` كان بيرمي `IllegalStateException` بنص عربي، و`probe`
/// كان بيحاول يخمّن النوع من النص ده تاني — يعني التصنيف كان بيضيع ويعاد
/// تخمينه. لما النوع يبقى معروف في مكانه، بنوصّله زي ما هو.
internal class EngineFailure(val kind: String, message: String) : Exception(message)
