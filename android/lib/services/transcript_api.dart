import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// لغة ترجمة راجعة من خدمة النص.
class TranscriptLanguage {
  const TranscriptLanguage({required this.code, required this.label, required this.auto});

  final String code;
  final String label;
  final bool auto;
}

enum TranscriptStatus {
  /// الخدمة ردت بقايمة لغات.
  ok,

  /// الخدمة ردت 200 بقايمة فاضية: الفيديو فعلًا مالوش ترجمة.
  empty,

  /// الخدمة فشلت (شبكة، مهلة، 5xx، رد مش مفهوم).
  failed,
}

/// سبب الفشل بالتفصيل، جانب الحالة.
///
/// `status` بيقول «نجح / فاضي / فشل»، والسبب بيقول الفشل كان إيه بالظبط:
/// 429 غير 502 غير مهلة غير رد HTML. اللي بيتعرض للمستخدم لسه جملة واحدة
/// مفهومة، لكن التشخيص والأدمن بيفرّقوا، ومفيش رد مشوه بيتحسب «مفيش ترجمة».
enum TranscriptFailure {
  /// مفيش فشل: نجح، أو إجابة نهائية مفهومة (قايمة فاضية).
  none,

  /// 429: الخدمة بتحد من الطلبات. إعادة فورية بتزوّد المشكلة.
  rateLimited,

  /// 5xx: الخدمة واقعة، مش الفيديو.
  serverError,

  /// رد HTTP تاني غير 200.
  httpError,

  /// رد مش JSON، أو صفحة HTML خطأ، أو شكل مش مفهوم.
  malformed,

  /// الخدمة ماردتش في الوقت المحدد.
  timedOut,

  /// الشبكة نفسها: مفيش اتصال أو الاتصال اتقطع.
  network,
}

class TranscriptLanguages {
  const TranscriptLanguages({
    required this.status,
    this.languages = const <TranscriptLanguage>[],
    this.message,
    this.failure = TranscriptFailure.none,
  });

  final TranscriptStatus status;
  final List<TranscriptLanguage> languages;

  /// سبب الفشل بكلام قصير يتعرض للمستخدم.
  final String? message;

  /// سبب الفشل بالتفصيل للتشخيص.
  final TranscriptFailure failure;
}

class TranscriptFile {
  const TranscriptFile({
    required this.status,
    this.vtt,
    this.message,
    this.failure = TranscriptFailure.none,
  });

  final TranscriptStatus status;
  final String? vtt;
  final String? message;

  /// سبب الفشل بالتفصيل للتشخيص.
  final TranscriptFailure failure;
}

/// تصنيف رد غير ناجح: 429، 5xx، أو أي كود تاني.
TranscriptFailure _failureOfStatus(int code) {
  if (code == 429) return TranscriptFailure.rateLimited;
  if (code >= 500) return TranscriptFailure.serverError;
  return TranscriptFailure.httpError;
}

class TranscriptHttpResponse {
  const TranscriptHttpResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

typedef TranscriptFetcher = Future<TranscriptHttpResponse> Function(Uri uri);

/// خدمة نص خارجية مجانية بلا مفتاح: بتدي قايمة لغات الفيديو وملف vtt.
///
/// دي أول طريقة للترجمة، والمحرك وراها كاحتياطي. الخدمة مش بتاعتنا وبتقع
/// أحيانًا (502)، فكل فشل هنا بيرجع حالة مفهومة بدل ما يرمي استثناء أو
/// يعلّق الشيت.
class TranscriptApi {
  TranscriptApi({TranscriptFetcher? fetcher, this.timeout = const Duration(seconds: 8)})
      : _fetch = fetcher ?? _httpFetch;

  final TranscriptFetcher _fetch;
  final Duration timeout;

  static const String base = 'https://youtubetextconverter.com/api/public/v1/transcript';

  static Future<TranscriptHttpResponse> _httpFetch(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    // Future.timeout مابيقطعش الطلب: بيبطّل يستنى بس. فبنقفل الكلاينت بنفسنا
    // عند المهلة، والاتصال بيتقطع فعلًا.
    void abort() => client.close(force: true);
    try {
      final request = await client.getUrl(uri).timeout(
            const Duration(seconds: 8),
            onTimeout: () {
              abort();
              throw TimeoutException('connection');
            },
          );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json, text/vtt, */*');
      final response = await request.close().timeout(
            const Duration(seconds: 8),
            onTimeout: () {
              abort();
              throw TimeoutException('headers');
            },
          );
      final body = await response.transform(utf8.decoder).join().timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              abort();
              throw TimeoutException('body');
            },
          );
      return TranscriptHttpResponse(response.statusCode, body);
    } finally {
      abort();
    }
  }

  Uri _uri(String url, {String format = 'json', String? lang}) =>
      Uri.parse(base).replace(queryParameters: <String, String>{
        'url': url,
        if (lang != null && lang.isNotEmpty) 'lang': lang,
        'format': format,
      });

  /// قايمة اللغات اللي الفيديو عنده فعلًا.
  Future<TranscriptLanguages> languages(String url) async {
    if (url.trim().isEmpty) {
      return const TranscriptLanguages(
        status: TranscriptStatus.failed,
        message: 'مفيش رابط للفيديو.',
      );
    }
    try {
      final response = await _fetch(_uri(url)).timeout(timeout);
      if (response.statusCode != 200) {
        return TranscriptLanguages(
          status: TranscriptStatus.failed,
          message: 'ردت ${response.statusCode}.',
          failure: _failureOfStatus(response.statusCode),
        );
      }
      final body = response.body.trimLeft();
      // صفحة HTML أو نص حر: الرد مش من الخدمة أصلًا (بوابة، كابتشا، صفحة خطأ).
      if (body.startsWith('<')) {
        return const TranscriptLanguages(
          status: TranscriptStatus.failed,
          message: 'الرد مش مفهوم.',
          failure: TranscriptFailure.malformed,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return const TranscriptLanguages(
          status: TranscriptStatus.failed,
          message: 'الرد مش مفهوم.',
          failure: TranscriptFailure.malformed,
        );
      }
      // الخدمة بترجّع خطأها جوّه رد 200 كمان (زي CRAWL_HTTP_502).
      final error = _errorOf(decoded);
      if (error != null) {
        return TranscriptLanguages(status: TranscriptStatus.failed, message: error);
      }
      final list = decoded['availableLanguages'];
      final out = <TranscriptLanguage>[];
      if (list is List) {
        for (final item in list) {
          if (item is! Map) continue;
          final code = (item['languageCode'] ?? '').toString();
          if (code.isEmpty) continue;
          final label = _cleanLabel((item['label'] ?? code).toString());
          out.add(TranscriptLanguage(code: code, label: label, auto: item['auto'] == true));
        }
      }
      if (out.isEmpty) return const TranscriptLanguages(status: TranscriptStatus.empty);
      return TranscriptLanguages(status: TranscriptStatus.ok, languages: out);
    } on TimeoutException {
      return const TranscriptLanguages(
        status: TranscriptStatus.failed,
        message: 'ماردتش في الوقت.',
        failure: TranscriptFailure.timedOut,
      );
    } on FormatException {
      return const TranscriptLanguages(
        status: TranscriptStatus.failed,
        message: 'الرد مش مفهوم.',
        failure: TranscriptFailure.malformed,
      );
    } catch (_) {
      return const TranscriptLanguages(
        status: TranscriptStatus.failed,
        message: 'مش عارف أوصلها.',
        failure: TranscriptFailure.network,
      );
    }
  }

  /// ملف الترجمة نفسه، بصيغة vtt.
  ///
  /// الترجمة التلقائية كودها زي en-auto، والخدمة بترجّع ملف فاضي لو
  /// اتبعتلها كده، فبنعيد مرة واحدة بالكود الأساسي (en).
  Future<TranscriptFile> vtt(String url, {String? lang}) async {
    if (url.trim().isEmpty) {
      return const TranscriptFile(status: TranscriptStatus.failed, message: 'مفيش رابط للفيديو.');
    }
    final first = await _vttOnce(url, lang);
    final code = (lang ?? '').toLowerCase();
    if (first.status == TranscriptStatus.ok) return first;
    if (code.contains('-auto')) {
      final base = code.split('-').first;
      if (base.isNotEmpty) {
        final retry = await _vttOnce(url, base);
        if (retry.status == TranscriptStatus.ok) return retry;
        return retry;
      }
    }
    return first;
  }

  Future<TranscriptFile> _vttOnce(String url, String? lang) async {
    try {
      final response = await _fetch(_uri(url, format: 'vtt', lang: lang)).timeout(timeout);
      if (response.statusCode != 200) {
        return TranscriptFile(
          status: TranscriptStatus.failed,
          message: 'ردت ${response.statusCode}.',
          failure: _failureOfStatus(response.statusCode),
        );
      }
      final body = response.body;
      // رد JSON معناه خطأ من الخدمة، مش ترجمة.
      final error = _errorOfJson(body);
      if (error != null) {
        return TranscriptFile(
          status: TranscriptStatus.failed,
          message: error,
          failure: TranscriptFailure.serverError,
        );
      }
      // صفحة HTML أو أي نص مش ترجمة: مش «مفيش ترجمة»، ده رد مش مفهوم.
      if (body.trimLeft().startsWith('<')) {
        return const TranscriptFile(
          status: TranscriptStatus.failed,
          message: 'الرد مش ترجمة.',
          failure: TranscriptFailure.malformed,
        );
      }
      // الملف لازم يكون فيه سطر توقيت حقيقي، وإلا ده مش ترجمة.
      if (body.trim().isEmpty || !body.contains('-->')) {
        return const TranscriptFile(
          status: TranscriptStatus.failed,
          message: 'الملف فاضي.',
          failure: TranscriptFailure.malformed,
        );
      }
      return TranscriptFile(status: TranscriptStatus.ok, vtt: body);
    } on TimeoutException {
      return const TranscriptFile(
        status: TranscriptStatus.failed,
        message: 'ماردتش في الوقت.',
        failure: TranscriptFailure.timedOut,
      );
    } catch (_) {
      return const TranscriptFile(
        status: TranscriptStatus.failed,
        message: 'مش عارف أوصلها.',
        failure: TranscriptFailure.network,
      );
    }
  }

  /// كود الخطأ من رد JSON، أو null لو الرد مش خطأ.
  static String? _errorOfJson(String body) {
    final trimmed = body.trimLeft();
    if (!trimmed.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) return _errorOf(decoded);
    } catch (_) {
      // مش JSON.
    }
    return null;
  }

  static String? _errorOf(Map decoded) {
    final error = decoded['error'];
    if (error is String && error.trim().isNotEmpty) return error.trim();
    return null;
  }

  /// اسم اللغة من الخدمة بييجي فيه «(auto)» في آخره، والواجهة بتضيف «تلقائي»
  /// بنفسها، فبنشيلها عشان ماتتكررش.
  static String _cleanLabel(String label) {
    var text = label.trim();
    for (final suffix in <String>['(auto)', '(Auto)', '(automatic)']) {
      if (text.endsWith(suffix)) text = text.substring(0, text.length - suffix.length).trim();
    }
    return text;
  }
}

/// حارس بسيط لحد الطلبات (429).
///
/// الخدمة لما ترد 429، إعادة المحاولة فورًا بتزوّد المشكلة وبتخلي الرد
/// يطول. فبعد أول 429 بنستنى فترة قبل أي طلب تاني، والتركة اللي فشلت
/// مابنضربهاش تاني في نفس الجلسة. ده مش إعادة محاولة ذكية: ده كفّ عن
/// الطرق على نفس الباب.
class TranscriptRateGuard {
  TranscriptRateGuard({
    this.cooldown = const Duration(seconds: 45),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration cooldown;
  final DateTime Function() _clock;
  DateTime? _blockedUntil;
  final Set<String> _deadTracks = <String>{};

  /// التركة دي فشلت بـ429 قبل كده؟
  bool isDead(String key) => _deadTracks.contains(key);

  /// لسه في فترة الهدنة؟
  bool get cooling {
    final until = _blockedUntil;
    if (until == null) return false;
    if (_clock().isAfter(until)) {
      _blockedUntil = null;
      return false;
    }
    return true;
  }

  /// الطلب ده يستاهل يتبعت؟
  bool allow(String key) => !isDead(key) && !cooling;

  /// رد 429: التركة بتموت، والهدنة بتبدأ.
  void noteRateLimited(String key) {
    _deadTracks.add(key);
    _blockedUntil = _clock().add(cooldown);
  }

  /// رد ناجح: الهدنة بتتشال (المشكلة كانت مؤقتة).
  void noteSuccess() {
    _blockedUntil = null;
  }
}
