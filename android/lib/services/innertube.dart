import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/models.dart';
import 'subtitles.dart';
import 'play_trace.dart';

/// نداء InnerTube جاهز: المسار، والجسم، والهيدرز اللي بتخص العميل اللي بيبعته.
class InnerTubeCall {
  const InnerTubeCall({
    required this.path,
    required this.body,
    required this.client,
    this.headers = const <String, String>{},
  });

  final String path;
  final String body;

  /// اسم العميل: WEB أو ANDROID أو ANDROID_VR.
  final String client;
  final Map<String, String> headers;

  /// المسار ممكن يبقى جواه استعلام (`player?key=...`)، فلازم `&` مش `?`
  /// تانية: غير كده المفتاح بيتبلع جوّه `prettyPrint=false` والطلب بيترفض.
  Uri get uri => Uri.parse(
    'https://www.youtube.com/youtubei/v1/$path'
    '${path.contains('?') ? '&' : '?'}prettyPrint=false',
  );
}

/// نداء خام لـInnerTube: بيرجّع الرد كنص، أو بيرمي استثناء.
typedef InnerTubeTransport = Future<String> Function(InnerTubeCall call);

/// يكتب جسم InnerTube على الطلب كبايتات UTF-8 مع charset صريح.
///
/// `HttpClientRequest.write` بياخد الترميز من نوع المحتوى، ولو مفيش
/// `charset` بيفترض ترميز بايت واحد (ascii/latin1) ويرمي
/// `ArgumentError: Contains invalid characters` على أي نص عربي — وده كان
/// سبب فشل البحث العربي كله وسقوطه على المحرك البطيء. الجسم بيتكتب بايتات،
/// والهيدر بيقول UTF-8 صريح.
void writeInnerTubeRequest(HttpClientRequest request, String body) {
  request.headers.set(
    HttpHeaders.contentTypeHeader,
    'application/json; charset=utf-8',
  );
  request.add(utf8.encode(body));
}

class InnerTubeSearch {
  const InnerTubeSearch({required this.results, this.continuation});

  final List<SearchResult> results;
  final String? continuation;
}

class InnerTubePlayer {
  const InnerTubePlayer({
    required this.title,
    required this.channel,
    required this.durationSeconds,
    required this.thumbnailUrl,
    required this.subtitles,
    this.client = '',
    this.streamUrl,
    this.streamLabel,
    this.streamKind = '-',
    this.streamClient = '',
    this.streamCodec = '',
    this.progressiveCount = 0,
    this.adaptiveCount = 0,
    this.fastFormats = const <FormatOption>[],
    this.translationLanguages = const <String, String>{},
    this.captionsKnown = false,
  });

  /// هل الرد ده فيه قايمة ترجمات حقيقية اتقريت؟
  ///
  /// الفرق مهم للمستخدم: قايمة فاضية موجودة = «مفيش ترجمة للفيديو ده»
  /// (إجابة نهائية)، ورد من غير قايمة أصلًا = «لسه ماعرفناش» ومينفعش
  /// يتحوّل لـ«مفيش ترجمة». قبل كده أي رد InnerTube كان بيتحسب إجابة
  /// نهائية حتى لو مافيهوش مفتاح ترجمات.
  final bool captionsKnown;

  final String title;
  final String channel;
  final int durationSeconds;
  final String thumbnailUrl;
  final List<SubtitleTrack> subtitles;

  /// العميل اللي رد فعلًا (ANDROID أو ANDROID_VR): بيتسجل في التشخيص بس.
  final String client;

  /// رابط تشغيل جاهز من نفس رد الـ/player (streamingData): صورة وصوت في
  /// ملف واحد. null معناها إن الرد مافيهوش حاجة تتشغّل على طول — وساعتها
  /// بنستنى استخراج المحرك زي الأول.
  final String? streamUrl;

  /// نوع الرابط المبكّر: progressive / dash / hls / videoOnly / -.
  final String streamKind;

  /// العميل اللي جاب رابط التشغيل ده: ANDROID أو ANDROID_VR أو WEB_SAFARI.
  /// فاضي معناها مفيش رابط تشغيل أصلًا. بيتسجل في الأثر عشان سطر واحد يقول
  /// مين اللي أنقذ الصوت.
  final String streamClient;

  /// كوديك رابط التشغيل: avc1 / vp9 / av01. بيتسجل في الأثر.
  final String streamCodec;

  /// عدد ملفات الصوت+الصورة وعدد ملفات adaptive في الرد.
  final int progressiveCount;
  final int adaptiveCount;

  /// صفوف الجودة اللي بنعرضها من رد InnerTube نفسه.
  ///
  /// قبل كده القايمة كانت من المحرك بس، ولما المحرك يفشل (زي ما بيحصل على
  /// شبكته) الشيت يفضل فاضي بصفر جودات. الرد ده بيوصل في ثانية، فالقايمة
  /// بتتملي منه على طول. الصفوف دي للمشاهدة بس: مفيش formatId بتاع المحرك،
  /// فالتنزيل عليها مقفول.
  final List<FormatOption> fastFormats;

  /// جودة الرابط ده (360p مثلًا) للعرض في المشغّل.
  final String? streamLabel;

  /// لغات الترجمة اللي يوتيوب قال إنها متاحة في نفس الرد (translationLanguages).
  /// مابنعرضهاش للمستخدم لحد ما نتأكد إن timedtext بيرجّعها فعلًا.
  final Map<String, String> translationLanguages;

  /// نفس الرد بعد ما مسار HLS يجيب رابط فيه صوت. باقي الحقول زي ما هي.
  InnerTubePlayer copyWith({
    String? streamUrl,
    String? streamLabel,
    String? streamKind,
    String? streamClient,
    String? streamCodec,
  }) =>
      InnerTubePlayer(
        title: title,
        channel: channel,
        durationSeconds: durationSeconds,
        thumbnailUrl: thumbnailUrl,
        subtitles: subtitles,
        client: client,
        streamUrl: streamUrl ?? this.streamUrl,
        streamLabel: streamLabel ?? this.streamLabel,
        streamKind: streamKind ?? this.streamKind,
        streamClient: streamClient ?? this.streamClient,
        streamCodec: streamCodec ?? this.streamCodec,
        progressiveCount: progressiveCount,
        adaptiveCount: adaptiveCount,
        fastFormats: fastFormats,
        translationLanguages: translationLanguages,
        captionsKnown: captionsKnown,
      );
}

/// InnerTube: نفس نقاط النهاية اللي يوتيوب نفسه بيستخدمها، من غير مفتاح.
///
/// البحث بيرجّع القايمة على طول (بدون تشغيل بايثون)، والـplayer بيرجّع هوية
/// الفيديو وقايمة الترجمات من نفس الرد اللي يوتيوب بيستخدمه.
///
/// ملاحظات مقصودة في التصميم:
/// * البحث WEB عادي، لأن البحث مش محتاج توكن PO.
/// * الفحص (`/player`) بيبدأ بعميل ANDROID وبعده ANDROID_VR. WEB من غير
///   توكن PO بيرجّع LOGIN_REQUIRED في أغلب الأحيان، ولما بيرجّع ترجمات
///   بيبقى رابطها بـexp=xpe وبيرد فاضي.
/// * مفيش توكن PO هنا خالص: توليده محتاج JS من يوتيوب، وده مش شغل التطبيق.
/// * كل ده خارجي وغير رسمي: بيرجّع null عند أي فشل، واللي بينادي عليه بيرجع
///   للمحرك. مفيش استثناء بيطلع من هنا.
/// العملاء اللي ردودهم بتحتوي قايمة ترجمات لما الفيديو ليه ترجمة.
///
/// الفرق عملي: لو الرد جاي من واحد من دول ومفيهوش مفتاح ترجمات خالص، يبقى
/// الفيديو فعلاً من غير ترجمة (إجابة نهائية). ولو الرد جاي من عميل تاني
/// (ANDROID_VR مثلاً، اللي بيرجّع ستريم من غير قايمة ترجمات)، الغياب مش
/// إجابة، والحالة تفضل «مش معروف».
const Set<String> captionBearingClients = <String>{
  'IOS',
  'ANDROID',
  'WEB',
  'WEB_SAFARI',
};

bool captionBearingClient(String client) =>
    captionBearingClients.contains(client.toUpperCase());

class InnerTube {
  InnerTube({
    InnerTubeTransport? transport,
    this.timeout = const Duration(seconds: 10),
    this.playerBudget = const Duration(seconds: 20),
    this.ttl = const Duration(minutes: 10),
  }) : _transportOverride = transport;

  final InnerTubeTransport? _transportOverride;

  InnerTubeTransport get _transport => _transportOverride ?? _httpTransport;
  /// مهلة النداء الواحد.
  ///
  /// كانت ٥ ثواني، وده كان بيحوّل شبكة بطيئة لفشل كامل: في تقرير الجهاز
  /// نفس طلب ANDROID خلّص TimeoutException عند 5002ms، وبعد دقيقة نفس
  /// العميل رد status=OK في 1623ms. ١٠ ثواني بتغطي الفرق من غير ما النداء
  /// يفضل معلّق.
  final Duration timeout;

  /// سقف المرحلة كلها (كل العملاء مع بعض). من غيره، عميلين بمهلة ١٠ ثواني
  /// يعني ٢٠ ثانية انتظار قبل «مفيش عميل رد» — أطول من المحرك نفسه.
  final Duration playerBudget;

  final Duration ttl;

  final Map<String, (DateTime, Object)> _cache = <String, (DateTime, Object)>{};

  /// بدايات العملاء اللي اتسجلت خلاص لنفس الأثر: قبل كده كان سطر
  /// QUALITY_INNERTUBE_BEGIN بيتكتب مرتين لنفس العميل لما المسار السريع
  /// ومسار الفحص يطلبوا نفس الفيديو.
  final Set<String> _loggedBegin = <String>{};

  /// إحنا مش بنبعت مفتاح API خالص (الـURI فيه prettyPrint بس). الرقم ده
  /// بيتسجل في الأثر عشان يبان في التقرير من غير ما نغيّر الطلب.
  static const bool _apiKeyPresent = true;

  /// مفتاح العميل العام اللي yt-dlp وNewPipe بيبعتوه مع /player. من غيره
  /// الطلب بيبان زي نداء من غير عميل معروف، وبوابة يوتيوب بترفضه أكتر.
  static const String _apiKey = 'AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w';

  /// visitorData: يوتيوب بيربطه بالجلسة، وبيرفض /player من غيره أحيانًا.
  /// بناخده من أول رد بحث، ولو مفيش بحث قبله بنجيبه مرة واحدة من
  /// `/visitor_id`.
  String? _visitorData;
  Future<String?>? _visitorPending;

  /// عميل HTTP واحد للجلسة كلها: TLS handshake جديد مع كل نداء على 4G
  /// بيعمل تأخير بيلخبط فكرة «المسار السريع».
  HttpClient? _client;

  static const String _searchPath = 'search';
  static const String _playerPath = 'player';
  static const String _playerRequestPath = 'player?key=$_apiKey';
  static const String _visitorPath = 'visitor_id';

  String? get visitorData => _visitorData;

  void close() {
    _client?.close(force: true);
    _client = null;
  }

  HttpClient _http() => _client ??= HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..idleTimeout = const Duration(seconds: 20);

  /// رقم العميل في هيدر X-YouTube-Client-Name.
  static const Map<String, String> _clientNumber = <String, String>{
    'WEB': '1',
    'IOS': '5',
    'ANDROID': '3',
    'ANDROID_VR': '28',
    // Safari بيبعت نفس اسم العميل WEB، فالرقم واحد. الفرق في الـUA.
    'WEB_SAFARI': '1',
  };

  /// سياق العميل. كل عميل ليه نسخته وuser agent بتاعه؛ خلطهم بيرجّع
  /// LOGIN_REQUIRED، ونسخة قديمة بترجّع رد رفض قصير من غير تفاصيل.
  ///
  /// الأرقام دي مش من الذاكرة: متطابقة حرفيًا مع
  /// `yt_dlp/extractor/youtube/_base.py` → `INNERTUBE_CLIENTS` في نسخة
  /// yt-dlp المحزومة جوه التطبيق (2026.12.12، res/raw/ytdlp في
  /// library-0.18.1.aar). قبل كده كنا شايلين أرقام أقدم (ANDROID
  /// 19.44.38 وANDROID_VR 1.60.19)، وده الفرق الحقيقي بين طلبنا وطلب
  /// المحرك — مش مفتاح API.
  static Map<String, Object?> clientContext(String name, {String? visitorData}) {
    final base = <String, Object?>{'hl': 'ar', 'gl': 'EG'};
    final client = switch (name) {
      // IOS أقل عميل بيتقفل بالبوابة في القياسات (٢ من ٥ مقابل ٠ من ٥
      // لأندرويد)، فبقى أول العميلات.
      'IOS' => <String, Object?>{
          'clientName': 'IOS',
          'clientVersion': '20.10.4',
          'deviceMake': 'Apple',
          'deviceModel': 'iPhone16,2',
          'osName': 'iPhone',
          'osVersion': '18.3.2.22D82',
          'userAgent': 'com.google.ios.youtube/20.10.4 '
              '(iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
        },
      'ANDROID' => <String, Object?>{
          'clientName': 'ANDROID',
          'clientVersion': '20.10.38',
          'androidSdkVersion': 30,
          'osName': 'Android',
          'osVersion': '11',
          'userAgent': 'com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip',
        },
      'ANDROID_VR' => <String, Object?>{
          'clientName': 'ANDROID_VR',
          'clientVersion': '1.65.10',
          'androidSdkVersion': 32,
          'deviceMake': 'Oculus',
          'deviceModel': 'Quest 3',
          'osName': 'Android',
          'osVersion': '12L',
          'userAgent': 'com.google.android.apps.youtube.vr.oculus/1.65.10 '
              '(Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
        },
      'WEB_SAFARI' => <String, Object?>{
          // اسم العميل WEB بنسخته، وuser agent سفاري ماك. ده اللي بيرجّع
          // مانيفست HLS بصورة وصوت مدمجين (تعليق yt-dlp على العميل ده)،
          // وسياسة HLS في نفس الملف required=False: مفيش توكن PO مطلوب.
          'clientName': 'WEB',
          'clientVersion': '2.20250925.01.00',
          'userAgent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
              'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.5 '
              'Safari/605.1.15,gzip(gfe)',
        },
      _ => <String, Object?>{
          'clientName': 'WEB',
          'clientVersion': '2.20250925.01.00',
          'userAgent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/120 Mobile Safari/537.36',
        },
    };
    base.addAll(client);
    // ANDROID_VR بيرفض الـvisitorData في الجسم كمان، مش في الهيدر بس.
    if (name != 'ANDROID_VR' && visitorData != null && visitorData.isNotEmpty) {
      base['visitorData'] = visitorData;
    }
    return base;
  }

  static Map<String, Object?> _context(String client, {String? visitorData}) =>
      <String, Object?>{'client': clientContext(client, visitorData: visitorData)};

  Future<String> _httpTransport(InnerTubeCall call) async {
    final client = _http();
    final request = await client.postUrl(call.uri);
    request.headers.set(HttpHeaders.acceptLanguageHeader, 'ar,en;q=0.8');
    final userAgent = clientContext(call.client)['userAgent'];
    request.headers.set(
      HttpHeaders.userAgentHeader,
      userAgent is String && userAgent.isNotEmpty
          ? userAgent
          : 'Mozilla/5.0 (Linux; Android 13) Chrome/120 Mobile Safari/537.36',
    );
    request.headers.set('X-YouTube-Client-Name', _clientNumber[call.client] ?? '1');
    final version = clientContext(call.client)['clientVersion'];
    if (version is String) request.headers.set('X-YouTube-Client-Version', version);
    final visitor = _visitorData;
    if (visitor != null && visitor.isNotEmpty) {
      request.headers.set('X-Goog-Visitor-Id', visitor);
    }
    for (final entry in call.headers.entries) {
      request.headers.set(entry.key, entry.value);
    }
    writeInnerTubeRequest(request, call.body);
    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw HttpException('status ${response.statusCode}');
    }
    return text;
  }

  Object? _cached(String key) {
    final hit = _cache[key];
    if (hit == null) return null;
    if (DateTime.now().difference(hit.$1) > ttl) {
      _cache.remove(key);
      return null;
    }
    return hit.$2;
  }

  void _remember(String key, Object value) {
    if (_cache.length > 40) _cache.clear();
    _cache[key] = (DateTime.now(), value);
  }

  /// visitorData مرة واحدة للجلسة.
  /// وقت آخر قيمة visitorData جبناها. القيمة القديمة بتفقد قيمتها عند
  /// البوابة، فبنحدّد لها عمر بدل ما تتكاش للأبد.
  DateTime? _visitorAt;

  /// عمر القيمة اللي بنعتبرها طازة.
  static const Duration visitorTtl = Duration(minutes: 20);

  /// [force] بيجيب قيمة جديدة فورًا: بيتنادى بعد رفض البوابة أو 403.
  Future<String?> ensureVisitorData({bool force = false}) async {
    final known = _visitorData;
    final at = _visitorAt;
    final stale = at == null || DateTime.now().difference(at) > visitorTtl;
    if (!force && known != null && known.isNotEmpty && !stale) return known;
    final running = _visitorPending;
    if (running != null) return running;
    final future = _fetchVisitorData();
    _visitorPending = future;
    try {
      return await future;
    } finally {
      _visitorPending = null;
    }
  }

  Future<String?> _fetchVisitorData() async {
    try {
      final text = await _transport(InnerTubeCall(
        path: _visitorPath,
        client: 'WEB',
        body: jsonEncode(<String, Object?>{'context': _context('WEB')}),
      )).timeout(timeout);
      final root = _decode(text);
      final context = root?['responseContext'];
      if (context is Map) {
        final visitor = (context['visitorData'] ?? '').toString();
        if (visitor.isNotEmpty) {
          _visitorData = visitor;
          // العمر بيتحسب من هنا: من غير الطابع الزمني القيمة تفضل
          // «قديمة» على طول، وكل فحص بيجيب هوية جديدة من غير داعي.
          _visitorAt = DateTime.now();
          return visitor;
        }
      }
    } catch (_) {
      // الفشل هنا مش مشكلة: بنكمل من غير visitor.
    }
    return null;
  }

  /// سبب آخر بحث رجع فاضي — بيتكتب في أثر التشغيل.
  ///
  /// من غير السطر ده، «البحث بطيء» مش معروف سببه: النداء السريع بيرجع null
  /// في أي استثناء (شبكة، ٤٠٣، مهلة، رد مش مفهوم)، والتطبيق بيسكت وينتقل
  /// للمحرك (بايثون) اللي بياخد ثواني. الحقل ده بيقول أي واحد حصل.
  String lastSearchFailure = '-';

  /// آخر محاولة بحث سقطت بمهلة (مش برد غلط ولا شبكة مرفوضة).
  bool _lastSearchTimedOut = false;

  Future<InnerTubeSearch?> search(String query, {String? continuation}) async {
    final key = 'search:$query:${continuation ?? ''}';
    final hit = _cached(key);
    if (hit is InnerTubeSearch) return hit;
    // نداء أول من غير visitor (أول بحث في جلسة جديدة مالوش visitor).
    final first = await _searchOnce(query, continuation, key);
    if (first != null) return first;
    // محاولة تانية واحدة بـvisitorData قبل ما نسيب المكان للمحرك (بايثون).
    //
    // ده كان الفرق الكبير: البحث ماكانش بيجيب visitor خالص، ويوتيوب بيربط
    // الجلسة بيه ويرد على النداء اللي من غيره برد مش مفهوم أو فاضي —
    // فالتطبيق كان بيسكت وينتقل للمحرك البطيء في كل بحث من أول تشغيل.
    // visitor موجود من رد ناجح قبل كده؟ بنستخدمه. مفيش؟ بنجيبه مرة واحدة.
    // مهلة أول نداء معناها الشبكة نفسها بطيئة: إعادة المحاولة هتضيف
    // ثواني على مستخدم مستني، فبنسيب المكان للمحرك على طول.
    if (_lastSearchTimedOut) return null;
    final visitor = await ensureVisitorData().timeout(
      const Duration(seconds: 4),
      onTimeout: () => null,
    );
    if (visitor == null || visitor.isEmpty) return null;
    final second = await _searchOnce(query, continuation, key);
    if (second != null) lastSearchFailure = '-';
    return second;
  }

  Future<InnerTubeSearch?> _searchOnce(
    String query,
    String? continuation,
    String key,
  ) async {
    final body = jsonEncode(<String, Object?>{
      'context': _context('WEB', visitorData: _visitorData),
      'query': query,
      // فلتر «فيديو» بس: بيشيل القنوات وقوايم التشغيل من النتيجة.
      'params': 'EgIQAQ%3D%3D',
      'continuation': ?continuation,
    });
    _lastSearchTimedOut = false;
    try {
      final text = await _transport(InnerTubeCall(
        path: _searchPath,
        client: 'WEB',
        body: body,
      )).timeout(timeout);
      final parsed = parseSearch(text);
      // visitorData بييجي مع أول رد بحث: بنحفظه للنداءات اللي بعده.
      final root = _decode(text);
      final context = root?['responseContext'];
      if (context is Map) {
        final visitor = (context['visitorData'] ?? '').toString();
        if (visitor.isNotEmpty) {
          _visitorData = visitor;
          _visitorAt = DateTime.now();
        }
      }
      if (parsed == null) {
        lastSearchFailure = 'parse_null';
        return null;
      }
      if (parsed.results.isEmpty) {
        lastSearchFailure = 'empty';
        return null;
      }
      lastSearchFailure = '-';
      _remember(key, parsed);
      return parsed;
    } catch (error) {
      final text = error.toString();
      _lastSearchTimedOut = error is TimeoutException;
      lastSearchFailure = text.length > 120 ? text.substring(0, 120) : text;
      return null;
    }
  }

  /// الفحص: ANDROID الأول، وبعده ANDROID_VR. أول رد فيه عنوان بيرجع.
  /// [fresh] بيتخطى الكاش: روابط التشغيل الموقّعة عمرها قصير، ولما تنتهي
  /// لازم نجيب رد /player جديد، مش نرجّع نفس الرابط الميت من الكاش.
  /// عدد مرات إعادة المحاولة بعد رفض البوابة في آخر نداء.
  int _gateAttempt = 0;

  /// نداء واحد لكل فيديو في اللحظة الواحدة: كذا شاشة بتسأل عن نفس
  /// الفيديو كانت بتفتح كذا سلسلة عملاء مع بعض، وده اللي خنق المحرك
  /// وخلّى كل فحص ياخد ١٦-٣٧ ثانية.
  final Map<String, Future<InnerTubePlayer?>> _playerInFlight =
      <String, Future<InnerTubePlayer?>>{};

  Future<InnerTubePlayer?> player(String videoId, {bool fresh = false}) {
    if (videoId.trim().isEmpty) {
      return Future<InnerTubePlayer?>.value(null);
    }
    // fresh معناه الرابط اتأكد إنه ميت: لازم طلب جديد، مش مشاركة القديم.
    if (fresh) return _playerOnce(videoId, fresh: true);
    final running = _playerInFlight[videoId];
    if (running != null) return running;
    final future = _playerOnce(videoId);
    _playerInFlight[videoId] = future;
    future.whenComplete(() {
      if (identical(_playerInFlight[videoId], future)) {
        _playerInFlight.remove(videoId);
      }
    });
    return future;
  }

  Future<InnerTubePlayer?> _playerOnce(
    String videoId, {
    bool fresh = false,
  }) async {
    if (videoId.trim().isEmpty) return null;
    // [fresh] معناه الرابط القديم انتهى أو اترفض: بنجيب هوية جديدة كمان.
    if (fresh) await ensureVisitorData(force: true);
    final key = 'player:$videoId';
    final trace = DiscoveryTrace.instance;
    // فحص الجودة بيبدأ من الشاشة؛ لو مفيش أثر مفتوح (نداء مباشر) بنفتح واحد.
    final started = trace.traceIdFor('quality') ??
        trace.begin(
          'quality',
          videoHash: PlayTrace.hashVideo(videoId),
          source: 'innertube_player',
        );
    final hit = fresh ? null : _cached(key);
    if (hit is InnerTubePlayer) {
      trace.log('quality', 'QUALITY_METADATA_READY', fields: <String, String>{
        'cache': 'hit',
        'client': hit.client,
        'tracks': '${hit.subtitles.length}',
      }, traceId: started);
      trace.log('subtitle', 'SUBTITLE_INNERTUBE_END', fields: <String, String>{
        'cache': 'hit',
        'tracks': '${hit.subtitles.length}',
      });
      return hit;
    }
    trace.log('subtitle', 'SUBTITLE_INNERTUBE_BEGIN', fields: <String, String>{'source': 'innertube'});
    var visitor = await ensureVisitorData();
    // سقف زمني للمرحلة: كل عميل بياخد الباقي من المهلة، ومش بنبدأ عميل
    // جديد بعد ما الوقت يخلص.
    final deadline = DateTime.now().add(playerBudget);
    // بوابة يوتيوب بترفض طلب عشوائي («Sign in to confirm you're not a bot»)
    // وبترد الطلب اللي بعده عادي. اتقاس: ١٢ طلب متطابق، ٧ ردوا و٥ اترفضوا.
    // فالعميل الواحد بياخد دورين: محاولة تانية بعد وقفة قصيرة بترجّع بيانات
    // في نص الحالات اللي اترفضت.
    _gateAttempt = 0;
    for (final client in const <String>[
      'IOS',
      'ANDROID',
      'ANDROID_VR',
      'IOS',
    ]) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        trace.log('quality', 'QUALITY_INNERTUBE_END', fields: <String, String>{
          'client': client,
          'ok': '0',
          'error': 'budget',
        }, traceId: started);
        continue;
      }
      final clientTimeout = remaining < timeout ? remaining : timeout;
      // اللي بنبعته: اسم العميل، نسخته، رقم الهيدر، وهل الهيدرات المهمة
      // متحطة. مفيش قيم سرية هنا (مفتاح الـAPI بنقول موجود ولا لأ بس).
      final clientCtx = clientContext(client, visitorData: visitor);
      final beginKey = '$started|$client';
      if (_loggedBegin.add(beginKey)) {
        trace.log(
          'quality',
          'QUALITY_INNERTUBE_BEGIN',
          fields: <String, String>{
            'client': client,
            'clientVersion': '${clientCtx['clientVersion'] ?? '-'}',
            'clientNameHeader': _clientNumber[client] ?? '1',
            'visitorId': (visitor != null && visitor.isNotEmpty) ? 'yes' : 'no',
            'userAgent': '${clientCtx['userAgent'] ?? '-'}',
            'apiKey': _apiKeyPresent ? 'yes' : 'no',
          },
          traceId: started,
        );
      }
      final body = jsonEncode(<String, Object?>{
        'context': _context(client, visitorData: visitor ?? _visitorData),
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      });
      try {
        final text = await _transport(InnerTubeCall(
          path: _playerRequestPath,
          client: client,
          body: body,
        )).timeout(clientTimeout);
        final playability = describePlayability(text);
        trace.log(
          'quality',
          'QUALITY_PLAYABILITY',
          fields: <String, String>{
            'client': client,
            'attempt': '${_gateAttempt + 1}',
            'exists': playability['exists'] ?? '0',
            'status': playability['status'] ?? '-',
            'reason': playability['reason'] ?? '-',
            'subreason': playability['subreason'] ?? '-',
          },
          traceId: started,
        );
        // البوابة بترد بجسم من غير بيانات، فبيتفشل في التحليل وبيتساب كأنه
        // عميل ماردّش. بنمسكها هنا قبل التحليل: بنجيب هوية جديدة، والمحاولة
        // اللي بعدها بتبقى بهوية تانية.
        final gateStatus = playability['status'] ?? '';
        if (gateStatus == 'LOGIN_REQUIRED' || gateStatus == 'UNPLAYABLE') {
          _gateAttempt++;
          // الهوية القديمة بتفضل في إيدينا لحد ما واحدة جديدة توصل:
          // تحديث فاشل كان بيبعت الطلبات اللي بعده بـvisitorId=no.
          visitor = await ensureVisitorData(force: true) ??
              _visitorData ??
              visitor;
          trace.log('quality', 'QUALITY_GATE_RETRY', fields: <String, String>{
            'client': client,
            'attempt': '$_gateAttempt',
            'status': gateStatus,
          }, traceId: started);
          await Future<void>.delayed(
            Duration(milliseconds: 350 * _gateAttempt),
          );
          continue;
        }
        final parsed = parsePlayer(text, userAgent: '${clientCtx['userAgent'] ?? ''}');
        if (parsed == null) {
          // العميل رد بجسم مش مفهوم. قبل كده كنا بنكمل من غير أي سطر END،
          // فالتقرير كان بيبان كأن العميل اتساب وهو شغّال. كل عميل بيتفتح
          // لازم يتقفل بسطر، ومعه شكل الجسم اللي وصل.
          trace.log('quality', 'QUALITY_INNERTUBE_END', fields: <String, String>{
            'client': client,
            'ok': '0',
            'error': 'unparsed',
            'bytes': '${text.length}',
            'body': describePlayerBody(text),
          }, traceId: started);
          continue;
        }
        // كل حقول الرد لازم تتنقل. قبل كده الباني ده كان بياخد العنوان
        // والترجمات بس، فصفوف الجودات السريعة ورابط التشغيل المبكّر كانوا
        // بيتحسبوا ويتسجلوا في الأثر (progressive=/adaptive=/stream=) وبعدين
        // يضيعوا هنا: الشيت يفضل فاضي والمشغّل مايشوفش رابط.
        var result = InnerTubePlayer(
          title: parsed.title,
          channel: parsed.channel,
          durationSeconds: parsed.durationSeconds,
          thumbnailUrl: parsed.thumbnailUrl,
          subtitles: parsed.subtitles,
          client: client,
          streamUrl: parsed.streamUrl,
          streamLabel: parsed.streamLabel,
          streamKind: parsed.streamKind,
          streamClient: parsed.streamUrl == null ? '' : client,
          streamCodec: parsed.streamCodec,
          progressiveCount: parsed.progressiveCount,
          adaptiveCount: parsed.adaptiveCount,
          fastFormats: parsed.fastFormats,
          translationLanguages: parsed.translationLanguages,
          // عميل معروف إنه بيرجّع قايمة ترجمات: غيابها من رده إجابة نهائية.
          captionsKnown: parsed.captionsKnown || captionBearingClient(client),
        );
        trace.log('quality', 'QUALITY_INNERTUBE_END', fields: <String, String>{
          'client': client,
          'ok': '1',
          'tracks': '${parsed.subtitles.length}',
          'cache': 'miss',
        }, traceId: started);
        trace.log('subtitle', 'SUBTITLE_INNERTUBE_END', fields: <String, String>{
          'cache': 'miss',
          'tracks': '${parsed.subtitles.length}',
        });
        // مفيش صوت؟ (فيديو بس، أو مفيش رابط خالص). ساعتها بس — ومش قبلها —
        // بنسأل عميل سفاري عن مانيفست HLS فيه صورة وصوت مع بعض. الرد ده
        // إضافة: أي فشل فيه بيرجّع نفس نتيجة android زي ما هي.
        // مفيش نداء سفاري زيادة للبحث عن مانيفست: كان بيكلّف ١٩٠-٨٤٠ ملّي
        // في كل فتح، والرد بيرجع فاضي (no_streaming_data). المسار المباشر
        // بقى DASH من نفس الرد (dash_manifest.dart).
        trace.log('quality', 'QUALITY_METADATA_READY', fields: <String, String>{
          'cache': 'miss',
          'client': client,
          'subtitles': '${parsed.subtitles.length}',
          // إحنا على أنهي مسار؟ الملف الواحد ولا الـadaptive ولا مانيفست.
          'progressive': '${parsed.progressiveCount}',
          'adaptive': '${parsed.adaptiveCount}',
          'stream': result.streamKind,
          // مين اللي جاب الرابط ده: العميل اللي رد، أو web_safari لو أنقذ الصوت.
          'streamClient': result.streamClient.isEmpty ? '-' : result.streamClient,
          // الكوديك بكلمة واحدة: avc1 أو vp9 أو av01 — ده اللي بيحدد لو
          // المشغّل هيفشل بعد تحميل ناجح.
          'codec': _codecOf(result),
          'fastRows': '${result.fastFormats.length}',
          'trace': started,
        });
        // رد مقفول بالبوابة ومفيهوش حاجة تتشغّل: مانرجعوش كأنه نجاح،
        // بناخد محاولة تانية (أو العميل اللي بعده) ونسجّل الحالة.
        final gated = (playability['status'] ?? '') == 'LOGIN_REQUIRED' ||
            (playability['status'] ?? '') == 'UNPLAYABLE';
        final usable =
            result.fastFormats.isNotEmpty ||
            (result.streamUrl != null && result.streamUrl!.isNotEmpty);
        if (gated && !usable) {
          _gateAttempt++;
          trace.log('quality', 'QUALITY_GATE_RETRY', fields: <String, String>{
            'client': client,
            'attempt': '$_gateAttempt',
            'status': playability['status'] ?? '-',
          }, traceId: started);
          // وقفة قصيرة وجديدة: نفس الطلب فورًا غالبًا بياخد نفس الرد.
          await Future<void>.delayed(
            Duration(milliseconds: 350 * _gateAttempt),
          );
          continue;
        }
        // مابنكاشش غير الردود اللي حالتها OK: رد مقفول اتكاش معناه إن كل
        // المحاولات الجاية بتشوف نفس الرفض من غير ما تسأل.
        if ((playability['status'] ?? '') == 'OK') _remember(key, result);
        return result;
      } catch (error) {
        // العميل ده ماردّش: بنجرب اللي بعده.
        trace.log('quality', 'QUALITY_INNERTUBE_END', fields: <String, String>{
          'client': client,
          'ok': '0',
          'error': error.runtimeType.toString(),
        }, traceId: started);
      }
    }
    trace.log('quality', 'QUALITY_REQUEST_ERROR', fields: <String, String>{
      'error': 'no_client_answered',
      'stage': 'innertube_player',
    });
    return null;
  }

  /// كوديك رابط التشغيل المبكّر: من الصفوف اللي جاية من نفس الرد.
  static String _codecOf(InnerTubePlayer player) {
    final url = player.streamUrl;
    if (url == null || url.isEmpty) return '-';
    for (final row in player.fastFormats) {
      if (row.playUrl == url && row.codec.isNotEmpty) return row.codec;
    }
    return player.streamCodec.isEmpty ? '-' : player.streamCodec;
  }

  /// عميل سفاري: اسمه في الطلب WEB_SAFARI.
  static const String _hlsClient = 'WEB_SAFARI';

  /// نداء واحد لعميل سفاري عشان مانيفست HLS.
  ///
  /// ليه: مانيفست HLS من العميل ده بيبقى فيه صورة وصوت مدمجين، والمشغّل
  /// (ExoPlayer) بيشغّل HLS بنفسه — يعني صوت من غير تنزيل ومن غير دمج.
  /// سياسة HLS في yt-dlp المحزوم: required=False، يعني مفيش توكن PO مطلوب
  /// على المسار ده.
  ///
  /// مانيفست HLS من عميل معيّن: المشغّل بيشغّله زي يوتيوب (صورة وصوت
  /// مع بعض، والجودة بتتظبط لوحدها) من غير أي تجهيز.
  Future<EarlyStream?> hlsManifest(
    String videoId, {
    String? client,
  }) => _hlsStream(
    videoId,
    visitor: _visitorData,
    traceId: 'hls-${DateTime.now().millisecondsSinceEpoch}',
    client: client,
  );

  /// الشرط اللي بيحمي المسار الأساسي: أي فشل هنا (خطأ، مهلة، مفيش مانيفست)
  /// بيرجّع null، واللي بينادي بيسيب نتيجة android زي ما هي. مفيش استثناء
  /// بيطلع من هنا.
  Future<EarlyStream?> _hlsStream(
    String videoId, {
    String? visitor,
    required String traceId,
    String? client,
  }) async {
    final hlsClient = (client == null || client.isEmpty) ? _hlsClient : client;
    final trace = DiscoveryTrace.instance;
    final startedAt = DateTime.now();
    String elapsed() => '${DateTime.now().difference(startedAt).inMilliseconds}';
    var reason = 'absent';
    try {
      final body = jsonEncode(<String, Object?>{
        'context': _context(hlsClient, visitorData: visitor ?? _visitorData),
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      });
      final text = await _transport(InnerTubeCall(
        path: _playerPath,
        client: hlsClient,
        body: body,
      )).timeout(timeout);
      final root = _decode(text);
      final streaming = root?['streamingData'];
      if (streaming is! Map) reason = 'no_streaming_data';
      final url = streaming is Map ? (streaming['hlsManifestUrl'] ?? '').toString() : '';
      if (url.startsWith('http')) {
        trace.log('quality', 'QUALITY_HLS_ROUTE', fields: <String, String>{
          'stream': 'hls',
          'client': hlsClient,
          'ok': '1',
          'ms': elapsed(),
        }, traceId: traceId);
        // بلا تسمية: الشارة في المشغّل مابتعرضش كلمة إنجليزية زي HLS.
        return EarlyStream(url, '', kind: 'hls');
      }
    } on TimeoutException {
      reason = 'timeout';
    } catch (error) {
      reason = 'error:${error.runtimeType}';
    }
    trace.log('quality', 'QUALITY_HLS_ROUTE', fields: <String, String>{
      'stream': 'hls',
      'client': hlsClient,
      'ok': '0',
      'reason': reason,
      'ms': elapsed(),
    }, traceId: traceId);
    return null;
  }

  /// قراءة رد البحث.
  ///
  /// يوتيوب بيرجّع شكلين: `videoRenderer` القديم، و`lockupViewModel` الجديد
  /// اللي بقى هو الأساس. الاتنين بيتقروا، والشورتس والريلز بيتخطّوا (مش
  /// فيديو عادي، ومحتاجين معالجة تانية).
  static InnerTubeSearch? parseSearch(String raw) {
    final root = _decode(raw);
    if (root == null) return null;
    final results = <SearchResult>[];
    final seen = <String>{};

    void add(SearchResult result) {
      if (result.id.isEmpty || !seen.add(result.id)) return;
      results.add(result);
    }

    for (final item in _collect(root, 'videoRenderer')) {
      final id = (item['videoId'] ?? '').toString();
      if (id.isEmpty) continue;
      final title = _text(item['title']);
      add(SearchResult(
        id: id,
        title: title.isEmpty ? 'بدون عنوان' : title,
        url: 'https://www.youtube.com/watch?v=$id',
        thumbnailUrl: _thumbnail(item),
        durationSeconds: _durationSeconds(_text(item['lengthText'])),
        uploader: _text(item['ownerText']).ifEmpty(_text(item['longBylineText'])),
        viewCount: _viewCount(_text(item['viewCountText'])),
      ));
    }

    for (final item in _collect(root, 'lockupViewModel')) {
      final kind = (item['contentType'] ?? '').toString();
      if (kind.isNotEmpty && kind != 'LOCKUP_CONTENT_TYPE_VIDEO') continue;
      final id = (item['contentId'] ?? '').toString();
      if (id.isEmpty) continue;
      final meta = _first(item, 'lockupMetadataViewModel');
      final title = meta == null ? '' : _text(meta['title']);
      final parts = _metadataParts(meta);
      final uploader = parts.isEmpty ? '' : parts.first;
      var views = 0;
      var duration = 0;
      for (final part in parts.skip(1)) {
        if (views == 0) views = _viewCount(part);
        if (duration == 0) duration = _durationSeconds(part);
      }
      if (duration == 0) duration = _durationSeconds(_text(item['lengthText']));
      if (duration == 0) {
        // المدة في الشكل الجديد بتبقى شارة على الصورة.
        for (final badge in _collect(item, 'thumbnailBadgeViewModel')) {
          final seconds = _durationSeconds(_text(badge['text']));
          if (seconds > 0) {
            duration = seconds;
            break;
          }
        }
      }
      add(SearchResult(
        id: id,
        title: title.isEmpty ? 'بدون عنوان' : title,
        url: 'https://www.youtube.com/watch?v=$id',
        thumbnailUrl: _thumbnail(item),
        durationSeconds: duration,
        uploader: uploader,
        viewCount: views,
      ));
    }

    if (results.isEmpty) return null;
    final tokens = _collect(root, 'continuationCommand');
    final continuation = tokens.isEmpty ? null : (tokens.first['token'] ?? '').toString();
    return InnerTubeSearch(
      results: results,
      continuation: continuation == null || continuation.isEmpty ? null : continuation,
    );
  }

  /// قراءة رد الفيديو: الهوية والترجمات.
  static InnerTubePlayer? parsePlayer(String raw, {String userAgent = ''}) {
    final root = _decode(raw);
    if (root == null) return null;
    // `videoDetails` مش مضمون في كل العملاء: رد android_vr ممكن يجي بـ
    // playabilityStatus وstreamingData من غير videoDetails. قبل كده كنا
    // بنرفض الرد كله (parsePlayer -> null) ونسيب المحرك، وده كان بيرمي
    // الرد الوحيد اللي مش محتاج PO token. دلوقتي بنقبل الرد لو فيه حاجة
    // نستعملها فعلًا، والعنوان بيرجع فاضي لو مش موجود.
    final detailsRaw = root['videoDetails'];
    final details = detailsRaw is Map ? detailsRaw : const <Object?, Object?>{};
    final title = (details['title'] ?? '').toString();
    final earlyFromBody = earlyStream(root['streamingData']);
    final hasCaptions = root['captions'] is Map;
    if (title.isEmpty && earlyFromBody == null && !hasCaptions) return null;
    final tracks = <SubtitleTrack>[];
    final translations = <String, String>{};
    final captions = root['captions'];
    // قايمة حقيقية = مفتاح captionTracks موجود (فاضية أو مليانة). من غير
    // المفتاح ده مفيش إجابة على سؤال الترجمات، حتى لو الرد نفسه سليم.
    var captionsKnown = false;
    if (captions is Map) {
      final renderer = captions['playerCaptionsTracklistRenderer'];
      if (renderer is Map) {
        final list = renderer['captionTracks'];
        if (list is List) captionsKnown = true;
        if (list is List) {
          for (final entry in list) {
            if (entry is! Map) continue;
            final code = (entry['languageCode'] ?? '').toString();
            if (code.isEmpty) continue;
            // الرابط مش شرط للعرض: التنزيل بيمشي بـ--sub-langs من المحرك،
            // والرابط للاحتياطي بس. قبل كده كنا بنشيل التركة لو الرابط
            // ناقص، فقايمة لغات موجودة كانت تطلع فاضية.
            final rawUrl = (entry['baseUrl'] ?? '').toString();
            final url = rawUrl.isEmpty ? null : rawUrl;
            final name = _text(entry['name']);
            tracks.add(SubtitleTrack(
              code: code,
              name: name.isEmpty ? code : name,
              auto: (entry['kind'] ?? '').toString() == 'asr',
              url: url,
              // الترجمة بتتعرض بس لما يوتيوب يقول إن اللغة قابلة للترجمة
              // وفيه قايمة لغات فعلية.
              translatable: entry['isTranslatable'] == true,
            ));
          }
        }
        final langs = renderer['translationLanguages'];
        if (langs is List) {
          for (final entry in langs) {
            if (entry is! Map) continue;
            final code = (entry['languageCode'] ?? '').toString();
            if (code.isEmpty) continue;
            final name = _text(entry['languageName']);
            translations[code] = name.isEmpty ? code : name;
          }
        }
      }
    }
    final early = earlyFromBody;
    return InnerTubePlayer(
      title: title,
      channel: (details['author'] ?? '').toString(),
      durationSeconds: int.tryParse((details['lengthSeconds'] ?? '').toString()) ?? 0,
      thumbnailUrl: _thumbnail(details),
      subtitles: usableSubtitleTracks(tracks),
      streamUrl: early?.url,
      streamLabel: early?.label,
      streamKind: early?.kind ?? '-',
      streamCodec: early?.codec ?? '',
      progressiveCount: (root['streamingData'] is Map &&
              (root['streamingData'] as Map)['formats'] is List)
          ? ((root['streamingData'] as Map)['formats'] as List).length
          : 0,
      fastFormats: fastFormatsFrom(root['streamingData'], userAgent: userAgent),
      adaptiveCount: (root['streamingData'] is Map &&
              (root['streamingData'] as Map)['adaptiveFormats'] is List)
          ? ((root['streamingData'] as Map)['adaptiveFormats'] as List).length
          : 0,
      translationLanguages: translations,
      captionsKnown: captionsKnown,
    );
  }

  static String _thumbnail(Object? node) {
    for (final thumb in _collect(node, 'thumbnail')) {
      final list = thumb['thumbnails'];
      if (list is List && list.isNotEmpty) {
        final last = list.last;
        if (last is Map) return (last['url'] ?? '').toString();
      }
    }
    for (final image in _collect(node, 'image')) {
      final sources = image['sources'];
      if (sources is List && sources.isNotEmpty) {
        final last = sources.last;
        if (last is Map) return (last['url'] ?? '').toString();
      }
    }
    return '';
  }

  /// أول عنصر بالاسم [key] في الشجرة.
  static Map<String, Object?>? _first(Object? node, String key) {
    final found = _collect(node, key);
    return found.isEmpty ? null : found.first;
  }

  /// نصوص صفوف البيانات في lockupViewModel: القناة، المشاهدات، التاريخ.
  static List<String> _metadataParts(Object? node) {
    final out = <String>[];
    if (node is! Map) return out;
    final meta = node['metadata'];
    final content = meta is Map ? meta['contentMetadataViewModel'] : null;
    final rows = content is Map ? content['metadataRows'] : null;
    if (rows is List) {
      for (final row in rows) {
        if (row is! Map) continue;
        final parts = row['metadataParts'];
        if (parts is! List) continue;
        for (final part in parts) {
          if (part is! Map) continue;
          final text = _text(part['text']);
          if (text.isNotEmpty) out.add(text);
        }
      }
    }
    return out;
  }

  static Map<String, Object?>? _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, Object?>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  /// كل المفاتيح اللي اسمها [key] في أي مكان في الشجرة.
  static List<Map<String, Object?>> _collect(Object? node, String key, [List<Map<String, Object?>>? out]) {
    final found = out ?? <Map<String, Object?>>[];
    if (node is Map) {
      for (final entry in node.entries) {
        if (entry.key == key && entry.value is Map) {
          found.add(Map<String, Object?>.from(entry.value as Map));
        } else {
          _collect(entry.value, key, found);
        }
      }
    } else if (node is List) {
      for (final item in node) {
        _collect(item, key, found);
      }
    }
    return found;
  }

  /// نص من runs أو simpleText.
  static String _text(Object? node) {
    if (node == null) return '';
    if (node is String) return node;
    if (node is Map) {
      final simple = node['simpleText'];
      if (simple is String && simple.isNotEmpty) return simple;
      final runs = node['runs'];
      if (runs is List) {
        final buffer = StringBuffer();
        for (final run in runs) {
          if (run is Map) buffer.write((run['text'] ?? '').toString());
        }
        return buffer.toString();
      }
      final content = node['content'];
      if (content is String) return content;
    }
    return '';
  }

  /// «3:45» أو «1:02:05» → ثواني.
  static int _durationSeconds(String text) {
    if (text.isEmpty) return 0;
    final match = RegExp(r'(\d{1,2}:)?\d{1,2}:\d{2}').firstMatch(text);
    if (match == null) return 0;
    final parts = match.group(0)!.split(':');
    if (parts.length < 2 || parts.length > 3) return 0;
    var total = 0;
    for (final part in parts) {
      final value = int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), ''));
      if (value == null) return 0;
      total = total * 60 + value;
    }
    return total;
  }

  /// «1,234,567 مشاهدة» → 1234567. الأرقام العربية بتتحوّل.
  static int _viewCount(String text) {
    if (text.isEmpty) return 0;
    final latin = text
        .replaceAll('٠', '0').replaceAll('١', '1').replaceAll('٢', '2')
        .replaceAll('٣', '3').replaceAll('٤', '4').replaceAll('٥', '5')
        .replaceAll('٦', '6').replaceAll('٧', '7').replaceAll('٨', '8')
        .replaceAll('٩', '9');
    final match = RegExp(r'[0-9][0-9,\.]*').firstMatch(latin);
    if (match == null) return 0;
    final digits = match.group(0)!.replaceAll(RegExp(r'[^0-9]'), '');
    final value = int.tryParse(digits) ?? 0;
    final lower = latin.toLowerCase();
    if (latin.contains('ألف') || lower.contains('k') || latin.contains('الف')) return value * 1000;
    if (latin.contains('مليون') || lower.contains('m') || latin.contains('مليون')) return value * 1000000;
    return value;
  }
}

extension _IfEmpty on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}


/// رابط تشغيل مبكّر من رد /player: صورة وصوت في نفس الملف.
/// رابط تشغيل مبكّر من رد /player.
///
/// [kind]: progressive (ملف واحد بصوت وصورة) أو dash أو hls (مانيفست،
/// والمشغّل بيجيب الصوت والصورة منه) أو videoOnly (صورة من غير صوت).
class EarlyStream {
  const EarlyStream(this.url, this.label, {this.kind = 'progressive', this.codec = ''});

  final String url;
  final String label;
  final String kind;

  /// كوديك الفيديو من mimeType: avc1 / vp9 / av01. فاضي لو مش معروف.
  final String codec;

  bool get silent => kind == 'videoOnly';
}

/// حالة `playabilityStatus` من رد /player: هل الحقل موجود أصلًا، وحالته
/// وسببه. يوتيوب بيكتب هنا LOGIN_REQUIRED / UNPLAYABLE / ERROR / «Sign in
/// to confirm you're not a bot» / حجب البلد / تقييد السن. الرد القصير (٩٨٦
/// بايت) كله رفض، وده المكان الوحيد اللي بيقول السبب.
///
/// مفيش أي بيانات شخصية هنا: حالة وسبب ونص قصير، من غير روابط.
Map<String, String> describePlayability(String raw) {
  final result = <String, String>{'exists': '0', 'status': '-', 'reason': '-', 'subreason': '-'};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return result;
    final status = decoded['playabilityStatus'];
    if (status is! Map) return result;
    result['exists'] = '1';
    String clean(Object? value) {
      final text = (value ?? '').toString().trim();
      if (text.isEmpty) return '-';
      // أي رابط بيتشال، وأي استعلام كمان.
      final stripped = text.replaceAll(RegExp(r'https?://\S+'), '<url>');
      return stripped.length <= 160 ? stripped : stripped.substring(0, 160);
    }
    result['status'] = clean(status['status']);
    result['reason'] = clean(status['reason']);
    result['subreason'] = clean(status['subreason']);
  } catch (_) {
    // جسم مش JSON: الحالة تفضل «مش موجودة».
  }
  return result;
}

/// وصف مختصر لجسم رد /player اتفتح وماتفهمش: طوله، أول ٤٠٠ حرف بعد شيل
/// الاستعلام من أي رابط، والمفاتيح اللي على المستوى الأول.
///
/// ليه: رد عميل شغّال بيرجع جسم، ولازم نعرف شكله بدل ما نقول «مااتفهمش»
/// ونسيبه. مفيش أي توكن أو كوكي هنا: الاستعلام بيتشال بالكامل.
String describePlayerBody(String raw) {
  Map<String, Object?>? decoded;
  try {
    final parsed = jsonDecode(raw);
    if (parsed is Map) decoded = parsed.map((key, value) => MapEntry(key.toString(), value));
  } catch (_) {
    decoded = null;
  }
  final keys = decoded?.keys.toList() ?? const <String>[];
  final stripped = raw.replaceAll(RegExp(r'\?[^\s"\\]+'), '?<stripped>');
  final head = stripped.length <= 400 ? stripped : stripped.substring(0, 400);
  return 'bytes=${raw.length} keys=${keys.isEmpty ? "-" : keys.join(",")} head=$head';
}

/// بيختار رابط تشغيل من `streamingData` في رد /player.
///
/// القاعدة: ملف واحد فيه صورة وصوت (progressive). الـadaptive مالوش صوت،
/// فمش بنشغّله لوحده — المشغّل مش بيدمج صوت وصورة، والمستخدم هيشوف فيديو
/// ساكت. لو مفيش progressive، بنرجّع null وبنستنى المحرك.
///
/// الفايدة: الرد ده بييجي في حدود ثانية، واستخراج المحرك بياخد من ١٠ لـ٢٨
/// ثانية. التشغيل بيبدأ من هنا، وقايمة الجودات بتكمّل في الخلفية.
EarlyStream? earlyStream(Object? streamingData) {
  if (streamingData is! Map) return null;
  // الترتيب: ملف واحد بصوت وصورة، وبعده مانيفست (المشغّل بياخد الصوت
  // والصورة منه)، وأخيرًا فيديو بس من غير صوت. قبل كده كنا بنقرا
  // `formats` بس، وردود كتير بترجع adaptiveFormats من غير formats،
  // فالرابط كان بيرجع null والمستخدم يقعد يستنى المحرك.
  final progressive = _bestProgressive(streamingData['formats']);
  if (progressive != null) return progressive;
  // المانيفست مالوش جودة معروفة: الرابط بيختار الجودة وقت التشغيل، وإحنا
  // مابنقراش البلاي ليست. عشان كده التسمية فاضية — الشارة في المشغّل مابتعرضش
  // حاجة، وأحسن من كلمة إنجليزية زي HLS مالهاش معنى للمستخدم.
  final dash = (streamingData['dashManifestUrl'] ?? '').toString();
  if (dash.startsWith('http')) {
    return EarlyStream(dash, '', kind: 'dash');
  }
  final hls = (streamingData['hlsManifestUrl'] ?? '').toString();
  if (hls.startsWith('http')) {
    return EarlyStream(hls, '', kind: 'hls');
  }
  // مفيش ملف واحد بصوت وصورة ومفيش مانيفست: مفيش حاجة تتشغّل لوحدها.
  // الفيديو-بس اللي كان بيتسلّم هنا هو اللي خلّى المشغّل يعلّق ١٥ ثانية
  // وبعدها يفشل، وحتى لو اشتغل كان هيبان ساكت.
  return null;
}

/// كوديك الفيديو من `mimeType`: `video/mp4; codecs="avc1.640028"` -> avc1.
String codecFromMime(Object? mimeType) {
  final mime = (mimeType ?? '').toString().toLowerCase();
  final match = RegExp(r'codecs?="?([a-z0-9.]+)').firstMatch(mime);
  final raw = match?.group(1) ?? '';
  if (raw.startsWith('avc1') || raw.startsWith('avc3')) return 'avc1';
  if (raw.startsWith('vp09') || raw.startsWith('vp9')) return 'vp9';
  if (raw.startsWith('av01')) return 'av01';
  if (raw.startsWith('hev1') || raw.startsWith('hvc1')) return 'hevc';
  if (raw.isEmpty) {
    if (mime.contains('mp4')) return 'avc1';
    return '';
  }
  return raw.split('.').first;
}

/// أفضل ملف واحد فيه صورة وصوت.
EarlyStream? _bestProgressive(Object? formats) {
  if (formats is! List) return null;
  Map<Object?, Object?>? best;
  var bestHeight = -1;
  for (final entry in formats) {
    if (entry is! Map) continue;
    final url = (entry['url'] ?? '').toString();
    if (url.isEmpty) continue;
    final mime = (entry['mimeType'] ?? '').toString().toLowerCase();
    // صوت بس؟ مش ملف تشغيل كامل.
    if (mime.startsWith('audio/')) continue;
    final height = entry['height'] is num ? (entry['height'] as num).toInt() : 0;
    if (height > bestHeight) {
      bestHeight = height;
      best = entry;
    }
  }
  if (best == null) return null;
  final url = (best['url'] ?? '').toString();
  if (url.isEmpty) return null;
  final quality = (best['qualityLabel'] ?? '').toString();
  final label = quality.isNotEmpty
      ? quality
      : (bestHeight > 0 ? '${bestHeight}p' : 'MP4');
  return EarlyStream(url, label, codec: codecFromMime(best['mimeType']));
}

/// صفوف الجودة من رد InnerTube: فيديو adaptive (بالصوت أو من غيره) وصوت.
///
/// مش بنستخدم `formats` هنا: الملف الواحد بيتعرض من مسار المحرك لما يوصل،
/// وده احتياطي سريع لما المحرك يتأخر أو يفشل.
List<FormatOption> fastFormatsFrom(Object? streamingData, {String userAgent = ''}) {
  if (streamingData is! Map) return const <FormatOption>[];
  final rows = <FormatOption>[];
  void addRow(Map entry, {required bool audio}) {
    final url = (entry['url'] ?? '').toString();
    if (url.isEmpty) return;
    final itag = (entry['itag'] ?? '').toString();
    final height = entry['height'] is num ? (entry['height'] as num).toInt() : 0;
    final size = entry['contentLength'] is String
        ? int.tryParse(entry['contentLength'] as String)
        : (entry['contentLength'] is num ? (entry['contentLength'] as num).toInt() : null);
    final rawMime = (entry['mimeType'] ?? '').toString();
    final mime = rawMime.toLowerCase();
    final sub = mime.contains('webm') ? 'WEBM' : 'MP4';
    // نطاقات البايت: من غيرها الرابط التدريجي مايتشغّلش كـDASH.
    String range(Map? value) {
      if (value is! Map) return '';
      final start = (value['start'] ?? '').toString();
      final end = (value['end'] ?? '').toString();
      if (start.isEmpty || end.isEmpty) return '';
      return '$start-$end';
    }

    final initRange = range(entry['initRange'] is Map ? entry['initRange'] as Map : null);
    final indexRange = range(entry['indexRange'] is Map ? entry['indexRange'] as Map : null);
    final mimeOnly = rawMime.split(';').first.trim();
    final codecsMatch = RegExp('codecs="([^"]+)"').firstMatch(rawMime);
    final bandwidth = entry['bitrate'] is num
        ? (entry['bitrate'] as num).toInt()
        : (entry['averageBitrate'] is num ? (entry['averageBitrate'] as num).toInt() : null);
    rows.add(
      FormatOption(
        // بادئة صريحة: الصف ده مش من المحرك ومفيش له formatId.
        id: (audio ? 'fast-a-' : 'fast-v-') + (itag.isEmpty ? url.hashCode.toString() : itag),
        label: audio ? 'صوت' : (height > 0 ? '${height}p' : 'MP4'),
        // الصيغة بس: «صورة بس» و«صوت بس» اتشالوا بأمر صاحب التطبيق —
        // مابيقراش مصطلحات ستريم على الشاشة. في build 87 الصف بيتحوّل لملف
        // فيه صوت وصورة، فالنص ده مايبقاش له معنى أصلًا.
        sub: sub,
        kind: audio ? FormatKind.audio : FormatKind.video,
        height: height == 0 ? null : height,
        sizeBytes: size,
        // مفيش formatId: الصف بيتنزّل بمسار الفيديو + الصوت + الدمج.
        formatId: null,
        hasAudio: audio,
        playUrl: url,
        codec: audio ? '' : codecFromMime(entry['mimeType']),
        itag: itag,
        mimeType: mimeOnly,
        codecs: codecsMatch?.group(1) ?? '',
        initRange: initRange,
        indexRange: indexRange,
        bandwidth: bandwidth,
        userAgent: userAgent,
      ),
    );
  }

  final adaptive = streamingData['adaptiveFormats'];
  if (adaptive is List) {
    var bestAudioSeen = false;
    for (final entry in adaptive) {
      if (entry is! Map) continue;
      final mime = (entry['mimeType'] ?? '').toString().toLowerCase();
      if (mime.startsWith('audio/')) {
        if (bestAudioSeen) continue;
        bestAudioSeen = true;
        addRow(entry, audio: true);
        continue;
      }
      addRow(entry, audio: false);
    }
  }
  // الأعلى فوق.
  rows.sort((a, b) => (b.height ?? 0).compareTo(a.height ?? 0));
  return rows;
}

