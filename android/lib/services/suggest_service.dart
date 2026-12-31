/// اقتراحات البحث الحيّة: نفس اللي يوتيوب بيعمله — أول ما تكتب حرف، بتظهر
/// الاقتراحات تحته على طول.
///
/// كل حاجة هنا صافية وقابلة للاختبار: تحليل الرد، الكاش، وترتيب الطلبات.
/// الواجهة بترسم بس.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// أقصى عدد اقتراحات معروضة.
const int maxSuggestions = 8;

/// أقل عدد حروف يشغّل الاقتراحات: حرف واحد، عربي أو إنجليزي.
const int minSuggestChars = 1;

/// رابط الاقتراحات. `client=youtube` و`ds=yt` هما اللي بيخلوا الرد
/// اقتراحات يوتيوب مش بحث جوجل العادي.
Uri suggestUri(String query, {String hl = 'ar', String gl = 'EG'}) {
  return Uri.https('suggestqueries.google.com', '/complete/search', {
    'client': 'youtube',
    'ds': 'yt',
    'hl': hl,
    'gl': gl,
    'q': query,
  });
}

/// المدخل ده رابط؟ ساعتها مفيش اقتراحات: المستخدم لزق لينك، والشيت بيعرض
/// معاينة الفيديو بدل قايمة اقتراحات مالهاش معنى.
bool looksLikeUrlInput(String input) {
  final text = input.trim();
  if (text.isEmpty) return false;
  final lower = text.toLowerCase();
  if (lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.startsWith('www.')) {
    return true;
  }
  // "youtu.be/x" أو "tiktok.com/@x" من غير بروتوكول: نقطة + شرطة مائلة
  // أو مسافة مفيش.
  if (text.contains(' ') || !text.contains('.')) return false;
  final host = text.split('/').first;
  return RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$', caseSensitive: false)
      .hasMatch(host);
}

/// المفتاح اللي الاقتراحات بتتخزن بيه: المسافات الزيادة والحالة مش فارقة.
String suggestionCacheKey(String query) =>
    query.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// تحليل رد الاقتراحات. بيقبل تلات أشكال:
/// - JSON خام: `["cat", [["cat tv",0,[...]], ...], {...}]`
/// - رد XSSI: نفس الحاجة بس قبله سطر `)]}'`
/// - JSONP: `callback([...])`
///
/// بيرجّع قايمة فاضية لأي شكل مش مفهوم بدل ما يرمي: اقتراح مش موجود أحسن
/// من استثناء في نص الكتابة.
List<String> parseSuggestions(String body) {
  var text = body.trim();
  if (text.isEmpty) return const <String>[];
  // بادئة XSSI من جوجل.
  if (text.startsWith(")]}'")) {
    text = text.substring(4).trim();
  }
  // غلاف JSONP.
  final call = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$.]*\s*\(').firstMatch(text);
  if (call != null) {
    final start = text.indexOf('(', call.start);
    final end = text.lastIndexOf(')');
    if (start == -1 || end <= start) return const <String>[];
    text = text.substring(start + 1, end).trim();
  }
  if (!text.startsWith('[')) return const <String>[];
  dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return const <String>[];
  }
  if (decoded is! List || decoded.length < 2) return const <String>[];
  final raw = decoded[1];
  if (raw is! List) return const <String>[];

  final out = <String>[];
  final seen = <String>{};
  for (final entry in raw) {
    String? value;
    if (entry is String) {
      value = entry;
    } else if (entry is List && entry.isNotEmpty && entry.first is String) {
      // الشكل الحديث: [["cat tv", 0, [512, 433]], ...]
      value = entry.first as String;
    }
    if (value == null) continue;
    final text = value.trim();
    if (text.isEmpty) continue;
    if (!seen.add(text.toLowerCase())) continue;
    out.add(text);
    if (out.length >= maxSuggestions) break;
  }
  return out;
}

/// عميل الاقتراحات: كاش صغير، طلب واحد في المرة، ورقم تسلسلي بيمنع الرد
/// القديم إنه يكتب فوق الأحدث.
class SuggestClient {
  SuggestClient({
    Future<String?> Function(Uri uri)? fetch,
    this.timeout = const Duration(seconds: 3),
    this.cacheSize = 40,
  }) : _fetch = fetch ?? _httpFetch;

  final Future<String?> Function(Uri uri) _fetch;
  final Duration timeout;
  final int cacheSize;

  final Map<String, List<String>> _cache = <String, List<String>>{};
  int _sequence = 0;

  /// آخر اقتراحات رجعت، ومفتاحها — للاختبار والتشخيص.
  int get sequence => _sequence;

  static Future<String?> _httpFetch(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 3));
      request.headers.set(HttpHeaders.acceptLanguageHeader, 'ar,en;q=0.8');
      final response = await request.close().timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) return null;
      return await response.transform(utf8.decoder).join();
    } catch (_) {
      // مفيش نت أو الخدمة وقعت: مفيش اقتراحات، ومفيش رسالة خطأ للمستخدم.
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// بيجيب اقتراحات لـ[query]. بيرجّع null لو الرد جه متأخر (طلب أحدث بدأ
  /// بعده)، فالشاشة ماتكتبش اقتراحات مش بتاعة النص الحالي.
  Future<List<String>?> suggest(String query, {String hl = 'ar', String gl = 'EG'}) async {
    final key = suggestionCacheKey(query);
    if (key.isEmpty) return const <String>[];
    final cached = _cache[key];
    if (cached != null) return cached;

    final ticket = ++_sequence;
    String? body;
    try {
      body = await _fetch(suggestUri(query, hl: hl, gl: gl)).timeout(timeout);
    } catch (_) {
      body = null;
    }
    // رد متأخر: في طلب أحدث اتبعت بعده، فالرد ده مالوش لازمة.
    if (ticket != _sequence) return null;
    if (body == null) return const <String>[];
    final parsed = parseSuggestions(body);
    if (parsed.isEmpty) return parsed;
    _cache[key] = parsed;
    // كاش محدود: الأقدم بيخرج الأول.
    while (_cache.length > cacheSize) {
      _cache.remove(_cache.keys.first);
    }
    return parsed;
  }

  void clearCache() => _cache.clear();
}

/// بحث محلي في آخر عمليات البحث (بيظهر لما الحقل فاضي وهو مركّز).
List<String> filterRecentSearches(
  List<String> recent,
  String query, {
  int limit = maxSuggestions,
}) {
  final key = suggestionCacheKey(query);
  final out = <String>[];
  for (final entry in recent) {
    if (entry.trim().isEmpty) continue;
    if (key.isNotEmpty && !suggestionCacheKey(entry).contains(key)) continue;
    out.add(entry);
    if (out.length >= limit) break;
  }
  return out;
}
