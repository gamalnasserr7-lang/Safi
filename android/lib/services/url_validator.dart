/// فحص الرابط قبل ما يوصل للمحرك.
///
/// نفس القواعد متكررة في الطرف التاني، لأن الرابط بيعدي على أكتر من طبقة:
/// `UrlValidator.kt` على جانب أندرويد و`desktop/electron/url-validator.cjs`
/// على جانب الديسكتوب. الاختبارات في التلاتة بتستخدم نفس الحالات، فأي تغيير
/// في القواعد لازم يتعمل في التلاتة مع بعض.
///
/// السبب إن الفحص مهم: yt-dlp بيقبل مسارات محلية (`file://`) وعناوين على
/// الشبكة المحلية، والتطبيق بياخد الرابط من المستخدم مباشرة.
class UrlValidator {
  const UrlValidator._();

  static const Set<String> allowedSchemes = {'http', 'https'};

  /// سبب الرفض بالعربي، أو null لو الرابط مقبول.
  static String? problem(String? raw) {
    final text = (raw ?? '').trim();
    if (text.isEmpty) return 'الرابط فاضي.';
    if (RegExp(r'[\u0000-\u001F\u007F]').hasMatch(text)) {
      return 'الرابط فيه حروف غير مسموحة.';
    }
    if (text.startsWith('-')) return 'الرابط مش صحيح.';

    final uri = Uri.tryParse(text);
    if (uri == null) return 'الرابط مش مفهوم. الصق رابط كامل يبدأ بـ https://';
    if (!allowedSchemes.contains(uri.scheme.toLowerCase())) {
      return 'الروابط المسموحة بتبدأ بـ http:// أو https:// بس.';
    }
    if (uri.host.isEmpty) {
      return 'الرابط ناقص، تأكد إن فيه اسم موقع بعد https://';
    }
    if (isLocalOrPrivateHost(uri.host)) {
      return 'الرابط بيشاور على شبكة محلية أو على الجهاز نفسه، وده مش مسموح.';
    }
    return null;
  }

  static bool isAllowed(String? raw) => problem(raw) == null;

  /// هل الرابط ده playlist أو قناة؟
  ///
  /// العلامات: `list=` في الاستعلام، أو مسار `/playlist`، أو مسار قناة على
  /// يوتيوب (`/@handle` أو `/channel/` أو `/c/` أو `/user/`). الرابط العادي
  /// اللي فيه `list=` كجزء من تشغيل قائمة بيتعامل كـplaylist، وده المقصود.
  static bool looksLikePlaylist(String? raw) {
    final uri = Uri.tryParse((raw ?? '').trim());
    if (uri == null || uri.host.isEmpty) return false;
    if (uri.queryParameters.containsKey('list')) return true;
    final path = uri.path.toLowerCase();
    if (path.startsWith('/playlist')) return true;
    if (path.startsWith('/@')) return true;
    return path.startsWith('/channel/') || path.startsWith('/c/') || path.startsWith('/user/');
  }

  /// localhost و127/8 و10/8 و172.16/12 و192.168/16 و169.254/16 و::1.
  static bool isLocalOrPrivateHost(String host) {
    var h = host.toLowerCase().trim();
    if (h.startsWith('[') && h.endsWith(']')) h = h.substring(1, h.length - 1);
    if (h.isEmpty) return true;
    if (h == 'localhost' || h.endsWith('.localhost')) return true;
    if (h == '::1' || h == '0:0:0:0:0:0:0:1') return true;
    if (h.startsWith('::ffff:')) h = h.substring(7);

    final parts = h.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final part in parts) {
      if (part.isEmpty || part.length > 3) return false;
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) return false;
      octets.add(value);
    }
    if (octets[0] == 0 || octets[0] == 127) return true;
    if (octets[0] == 10) return true;
    if (octets[0] == 192 && octets[1] == 168) return true;
    if (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) return true;
    if (octets[0] == 169 && octets[1] == 254) return true;
    return false;
  }
}
