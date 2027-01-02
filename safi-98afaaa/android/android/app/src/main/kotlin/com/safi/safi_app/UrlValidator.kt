package com.safi.safi_app

import java.net.URI
import java.net.URISyntaxException

/// فحص الرابط قبل ما يوصل للمحرك.
///
/// نفس القواعد موجودة في `android/lib/services/url_validator.dart` وفي
/// `desktop/electron/url-validator.cjs`، والاختبارات في التلاتة بتستخدم نفس
/// الحالات. أي تعديل هنا لازم يتعمل هناك كمان.
///
/// السبب: yt-dlp بيقبل مسارات محلية (`file://`) وعناوين على الشبكة المحلية،
/// والتطبيق بياخد الرابط من المستخدم مباشرة. الفحص هنا هو الحاجز الأخير قبل
/// ما العملية تتشغّل.
object UrlValidator {

    private val CONTROL = Regex("[\\u0000-\\u001F\\u007F]")
    private val ALLOWED_SCHEMES = setOf("http", "https")

    /// سبب الرفض بالعربي، أو null لو الرابط مقبول.
    fun problem(raw: String?): String? {
        val text = raw?.trim().orEmpty()
        if (text.isEmpty()) return "الرابط فاضي."
        if (CONTROL.containsMatchIn(text)) return "الرابط فيه حروف غير مسموحة."
        if (text.startsWith("-")) return "الرابط مش صحيح."

        val uri = try {
            URI(text)
        } catch (error: URISyntaxException) {
            return "الرابط مش مفهوم. الصق رابط كامل يبدأ بـ https://"
        }
        val scheme = uri.scheme?.lowercase()
        if (scheme == null || scheme !in ALLOWED_SCHEMES) {
            return "الروابط المسموحة بتبدأ بـ http:// أو https:// بس."
        }
        val host = uri.host
        if (host.isNullOrBlank()) {
            return "الرابط ناقص، تأكد إن فيه اسم موقع بعد https://"
        }
        if (isLocalOrPrivateHost(host)) {
            return "الرابط بيشاور على شبكة محلية أو على الجهاز نفسه، وده مش مسموح."
        }
        // قايمة المواقع المرفوضة كانت موجودة في BlockedSources من غير ما حد
        // يستخدمها: الديسكتوب بيحجبها وأندرويد ماكانش بيحجب حاجة. الفحص هنا
        // عشان التلات منصات يبقوا بنفس القواعد.
        if (BlockedSources.isBlockedHost(host.lowercase())) {
            return BlockedSources.REFUSAL_MESSAGE
        }
        return null
    }

    /// بيرجّع الرابط منظّف، أو بيرمي IllegalArgumentException برسالة عربية.
    fun check(raw: String?): String {
        val reason = problem(raw)
        if (reason != null) throw IllegalArgumentException(reason)
        return raw!!.trim()
    }

    /// localhost و127/8 و10/8 و172.16/12 و192.168/16 و169.254/16،
    /// و::1 وfc00::/7 وfe80::/10 (الشبكات المحلية على IPv6) و`::`.
    fun isLocalOrPrivateHost(host: String): Boolean {
        var value = host.lowercase().trim()
        if (value.startsWith("[") && value.endsWith("]")) value = value.substring(1, value.length - 1)
        if (value.isEmpty()) return true
        if (value == "localhost" || value.endsWith(".localhost")) return true
        // عناوين IPv6 فيها نقطتين أو أكتر، ومابتتشبهش بالـIPv4.
        if (value.contains(':')) return isLocalOrPrivateV6(value)

        val parts = value.split(".")
        if (parts.size != 4) return false
        val octets = IntArray(4)
        for (index in parts.indices) {
            val part = parts[index]
            if (part.isEmpty() || part.length > 3) return false
            val number = part.toIntOrNull() ?: return false
            if (number < 0 || number > 255) return false
            octets[index] = number
        }
        if (octets[0] == 0 || octets[0] == 127) return true
        if (octets[0] == 10) return true
        if (octets[0] == 192 && octets[1] == 168) return true
        if (octets[0] == 172 && octets[1] in 16..31) return true
        if (octets[0] == 169 && octets[1] == 254) return true
        if (octets[0] == 100 && octets[1] in 64..127) return true
        return false
    }

    /// فحص IPv6. أي عنوان مش قادرين نفهمه بيترفض: الحاجز هنا أمان مش راحة.
    private fun isLocalOrPrivateV6(value: String): Boolean {
        // ::ffff:7f00:1 و::ffff:127.0.0.1: الشكلين بيوصلوا لنفس الـIPv4.
        if (value.startsWith("::ffff:")) {
            val tail = value.substring(7)
            if (tail.contains('.')) return isLocalOrPrivateHost(tail)
            val groups = expandV6(tail) ?: return true
            if (groups.size == 8 && groups.take(4).all { it == 0 } && groups[4] == 0 && groups[5] == 0) {
                return isLocalOrPrivateHost(
                    "${groups[6] shr 8}.${groups[6] and 0xff}.${groups[7] shr 8}.${groups[7] and 0xff}",
                )
            }
            return true
        }
        val groups = expandV6(value) ?: return true
        if (groups.all { it == 0 }) return true // ::
        if (groups.take(7).all { it == 0 } && groups[7] == 1) return true // ::1
        val first = groups[0]
        if (first and 0xfe00 == 0xfc00) return true // fc00::/7 (ULA)
        if (first and 0xffc0 == 0xfe80) return true // fe80::/10 link-local
        if (first and 0xffc0 == 0xfec0) return true // fec0::/10 site-local
        if (first == 0x2001 && groups[1] == 0x0db8) return true // documentation
        return false
    }

    /// فك IPv6 لمجموعة ٨ أجزاء، أو null لو مش مفهوم.
    private fun expandV6(value: String): IntArray? {
        if (value.isEmpty() || value.count { it == ':' } > 7 + 2) return null
        val halves = value.split("::")
        if (halves.size > 2) return null
        fun parse(text: String): List<Int>? {
            if (text.isEmpty()) return emptyList()
            val out = mutableListOf<Int>()
            for (group in text.split(":")) {
                if (group.isEmpty() || group.length > 4) return null
                val number = group.toIntOrNull(16) ?: return null
                out.add(number)
            }
            return out
        }
        val head = parse(halves.first()) ?: return null
        val tail = if (halves.size == 2) parse(halves.last()) ?: return null else emptyList()
        if (halves.size == 1 && head.size != 8) return null
        val zeros = 8 - head.size - tail.size
        if (zeros < 0) return null
        val groups = head + List(zeros) { 0 } + tail
        return if (groups.size == 8) groups.toIntArray() else null
    }
}
