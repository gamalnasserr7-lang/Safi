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
        return null
    }

    /// بيرجّع الرابط منظّف، أو بيرمي IllegalArgumentException برسالة عربية.
    fun check(raw: String?): String {
        val reason = problem(raw)
        if (reason != null) throw IllegalArgumentException(reason)
        return raw!!.trim()
    }

    /// localhost و127/8 و10/8 و172.16/12 و192.168/16 و169.254/16 و::1.
    fun isLocalOrPrivateHost(host: String): Boolean {
        var value = host.lowercase().trim()
        if (value.startsWith("[") && value.endsWith("]")) value = value.substring(1, value.length - 1)
        if (value.isEmpty()) return true
        if (value == "localhost" || value.endsWith(".localhost")) return true
        if (value == "::1" || value == "0:0:0:0:0:0:0:1") return true
        if (value.startsWith("::ffff:")) value = value.substring(7)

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
        return false
    }
}
