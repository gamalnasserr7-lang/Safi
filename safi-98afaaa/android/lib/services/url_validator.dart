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

  /// رابط تشغيل مقبول؟ http/https وبمضيف. بنستخدمها قبل ما نسلّم أي رابط
  /// للمشغّل (رابط من InnerTube أو من المحرك)، عشان سكيم غريب أو نص مش
  /// رابط مايوصلش للمشغّل أصلًا.
  static bool isPlayableStream(String? raw) {
    final text = (raw ?? '').trim();
    if (text.isEmpty) return false;
    final uri = Uri.tryParse(text);
    if (uri == null) return false;
    if (!allowedSchemes.contains(uri.scheme.toLowerCase())) return false;
    return uri.host.isNotEmpty;
  }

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
    if (isBlockedHost(uri.host)) {
      return blockedMessage;
    }
    return null;
  }

  /// نفس قايمة `BlockedSources.kt` بالحرف. الفحص هنا قبل أي نداء للمحرك،
  /// فالرابط المرفوض مابيوصلش للمحرك أصلًا.
  static const List<String> blockedDomains = <String>[
    'pornhub.com',
    'xvideos.com',
    'xnxx.com',
    'xhamster.com',
    'xhamster2.com',
    'redtube.com',
    'youporn.com',
    'spankbang.com',
    'beeg.com',
    'txxx.com',
    'hclips.com',
    'tube8.com',
    'porntrex.com',
    'motherless.com',
    'eporner.com',
    'sex.com',
    'brazzers.com',
    'realitykings.com',
    'bangbros.com',
    'naughtyamerica.com',
    'chaturbate.com',
    'stripchat.com',
    'livejasmin.com',
    'cam4.com',
    'bongacams.com',
    'onlyfans.com',
    'fansly.com',
    'manyvids.com',
  ];

  static const String blockedMessage =
      'الموقع ده مش مسموح في صافي. التطبيق بيرفض مواقع معروفة بس، ومابيفحصش محتوى الفيديو.';

  /// النطاق بيتحجب مع كل نطاق فرعي: m.pornhub.com بيتحجب مع pornhub.com.
  static bool isBlockedHost(String host) {
    final value = host.toLowerCase().trim().replaceAll(RegExp(r'\.$'), '');
    if (value.isEmpty) return false;
    return blockedDomains.any((domain) => value == domain || value.endsWith('.$domain'));
  }

  static bool isAllowed(String? raw) => problem(raw) == null;

  /// الرابط اللي المفروض يتفتح تلقائيًا عند فتح التطبيق، أو null.
  ///
  /// الفتح التلقائي بيحصل على رابط حقيقي بس: نص عادي في الحافظة (رسالة،
  /// رقم، جملة) مابيفتحش شاشة التنزيل ولا بيغيّر الشاشة العادية. الدرس من
  /// سلوك الشريط القديم: أي نص كان بيطلع له شريط، والنص العادي مش رابط.
  static String? autoOpenTarget({required bool enabled, String? text}) {
    if (!enabled) return null;
    final trimmed = text?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.contains(RegExp(r'\s'))) return null;
    return problem(trimmed) == null ? trimmed : null;
  }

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

  /// localhost و127/8 و10/8 و172.16/12 و192.168/16 و169.254/16،
  /// و::1 وfc00::/7 وfe80::/10 و`::` — نفس قواعد `UrlValidator.kt`.
  static bool isLocalOrPrivateHost(String host) {
    var h = host.toLowerCase().trim();
    if (h.startsWith('[') && h.endsWith(']')) h = h.substring(1, h.length - 1);
    if (h.isEmpty) return true;
    if (h == 'localhost' || h.endsWith('.localhost')) return true;
    if (h.contains(':')) return _isLocalOrPrivateV6(h);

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
    if (octets[0] == 100 && octets[1] >= 64 && octets[1] <= 127) return true;
    return false;
  }

  /// فحص IPv6. أي عنوان مش مفهوم بيترفض: ده حاجز أمان.
  static bool _isLocalOrPrivateV6(String value) {
    if (value.startsWith('::ffff:')) {
      final tail = value.substring(7);
      if (tail.contains('.')) return isLocalOrPrivateHost(tail);
      final groups = _expandV6(tail);
      if (groups != null && groups.sublist(0, 6).every((group) => group == 0)) {
        final high = groups[6];
        final low = groups[7];
        return isLocalOrPrivateHost('${high >> 8}.${high & 0xff}.${low >> 8}.${low & 0xff}');
      }
      return true;
    }
    final groups = _expandV6(value);
    if (groups == null) return true;
    if (groups.every((group) => group == 0)) return true; // ::
    if (groups.sublist(0, 7).every((group) => group == 0) && groups[7] == 1) return true; // ::1
    final first = groups[0];
    if (first & 0xfe00 == 0xfc00) return true; // fc00::/7
    if (first & 0xffc0 == 0xfe80) return true; // fe80::/10
    if (first & 0xffc0 == 0xfec0) return true; // fec0::/10
    if (first == 0x2001 && groups[1] == 0x0db8) return true; // documentation
    return false;
  }

  /// فك IPv6 لمجموعة ٨ أجزاء، أو null لو مش مفهوم.
  static List<int>? _expandV6(String value) {
    if (value.isEmpty) return null;
    final halves = value.split('::');
    if (halves.length > 2) return null;
    List<int>? parse(String text) {
      if (text.isEmpty) return <int>[];
      final out = <int>[];
      for (final group in text.split(':')) {
        if (group.isEmpty || group.length > 4) return null;
        final number = int.tryParse(group, radix: 16);
        if (number == null) return null;
        out.add(number);
      }
      return out;
    }

    final head = parse(halves.first);
    if (head == null) return null;
    final tail = halves.length == 2 ? parse(halves.last) : <int>[];
    if (tail == null) return null;
    if (halves.length == 1 && head.length != 8) return null;
    final zeros = 8 - head.length - tail.length;
    if (zeros < 0) return null;
    final groups = <int>[...head, ...List<int>.filled(zeros, 0), ...tail];
    return groups.length == 8 ? groups : null;
  }
}
