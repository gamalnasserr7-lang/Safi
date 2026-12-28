/// تنضيف الروابط والأسرار قبل أي نص بيتصدّر أو بيتشارك.
///
/// نفس القاعدة في الجانبين: بنسيب المخطط والمضيف والمسار وقيم `v` و`itag`
/// (بيفيدوا في التشخيص)، وبنشيل باقي الاستعلام: التوقيع، الانتهاء، التتبّع،
/// وأي `user:pass@`.
library;

final RegExp _urlPattern = RegExp(r'https?://[^\s"''<>]+');
final RegExp _secretPattern = RegExp(
  r'(cookie|authorization|bearer|set-cookie|x-api-key)(\s*[:=]\s*)(\S+)',
  caseSensitive: false,
);

/// رابط واحد: من غير استعلام حسّاس.
String redactUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '-';
  final schemeEnd = trimmed.indexOf('://');
  if (schemeEnd <= 0) return trimmed;
  final scheme = trimmed.substring(0, schemeEnd);
  final rest = trimmed.substring(schemeEnd + 3);
  final queryStart = rest.indexOf('?');
  final hashStart = rest.indexOf('#');
  var pathEnd = rest.length;
  if (queryStart >= 0 && queryStart < pathEnd) pathEnd = queryStart;
  if (hashStart >= 0 && hashStart < pathEnd) pathEnd = hashStart;
  var authorityAndPath = rest.substring(0, pathEnd);
  final slash = authorityAndPath.indexOf('/');
  final at = authorityAndPath.indexOf('@');
  if (at >= 0 && (slash < 0 || at < slash)) {
    authorityAndPath = authorityAndPath.substring(at + 1);
  }
  final kept = queryStart >= 0 ? _keepSafeParams(rest.substring(queryStart + 1)) : '';
  return kept.isEmpty ? '$scheme://$authorityAndPath' : '$scheme://$authorityAndPath?$kept';
}

/// أي نص فيه روابط أو هيدرز حساسة.
String redactText(String raw) {
  if (raw.isEmpty) return raw;
  var out = raw.contains('://') ? raw.replaceAllMapped(_urlPattern, (m) => redactUrl(m.group(0)!)) : raw;
  out = out.replaceAllMapped(_secretPattern, (m) => '${m.group(1)}${m.group(2)}<redacted>');
  return out;
}

String _keepSafeParams(String query) {
  final kept = <String>[];
  for (final pair in query.split('&')) {
    final name = pair.split('=').first;
    if (name == 'v' || name == 'itag') {
      final value = pair.contains('=') ? pair.substring(pair.indexOf('=') + 1) : '';
      if (value.isNotEmpty && value.length <= 32) kept.add('$name=$value');
    }
  }
  return kept.join('&');
}
