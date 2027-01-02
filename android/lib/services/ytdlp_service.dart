import 'package:flutter/services.dart';

import 'share_result.dart';

import '../models/models.dart';
import 'subtitles.dart';
import 'title_clean.dart';
import 'youtube_links.dart';

/// نتيجة فحص المحرك عند بدء التطبيق.
class EngineStatus {
  const EngineStatus({required this.ok, this.error});

  final bool ok;
  final String? error;
}

/// مكان الملفات اللي خلصت، بالاسم اللي المستخدم بيدوّر بيه في الجهاز.
///
/// الفيديو بيروح Movies/Safi والصوت Music/Safi عن طريق MediaStore، وعلى
/// الأجهزة اللي قبل أندرويد 10 بيفضل في مجلد التطبيق. القيم بتيجي من
/// الجانب الأصلي، والـfallback هنا للعرض بس لو القناة مش موصولة.
class SaveFolders {
  const SaveFolders({required this.video, required this.audio});

  final String video;
  final String audio;

  static const SaveFolders fallback = SaveFolders(
    video: 'Movies/Safi',
    audio: 'Music/Safi',
  );
}

/// نتيجة محاولة تحديث محرك yt-dlp من داخل التطبيق.
class EngineUpdate {
  const EngineUpdate({required this.ok, this.status, this.version, this.error});

  final bool ok;

  /// DONE أو ALREADY_UP_TO_DATE زي ما المكتبة بترجّعهم.
  final String? status;
  final String? version;
  final String? error;

  bool get wasAlreadyCurrent => status == 'ALREADY_UP_TO_DATE';
}

/// تشخيص الجهاز لصفحة الأدمن: من الجهاز نفسه، مش من الذاكرة.
class Diagnostics {
  const Diagnostics({
    required this.ytdlp,
    required this.ffmpegBinary,
    required this.ffmpegDir,
    required this.ffmpegBinList,
    required this.freeBytes,
    required this.stagingPath,
    required this.lastStage,
    required this.lastSelector,
    required this.lastError,
    required this.probeTimings,
    required this.report,
    this.prepareTimings = '',
    this.playTraceNative = '',
  });

  final String? ytdlp;
  final bool ffmpegBinary;
  final bool ffmpegDir;
  final String ffmpegBinList;
  final int freeBytes;
  final String stagingPath;
  final String lastStage;
  final String lastSelector;
  final String lastError;

  /// خط زمني لمسار «شاهد دلوقتي»: request / engine / extract / format / ready
  /// بالأجزاء من الثانية. فاضي لو مفيش محاولة مشاهدة.
  final String prepareTimings;

  /// سطور SAFI_PLAY اللي كتبها الجانب الأصلي على ساعة elapsedRealtimeNanos.
  /// فاضية لو مفيش تشغيل حصل من بعد آخر تشغيل للتطبيق.
  final String playTraceNative;

  /// أزمنة آخر فحص لكل عميل يوتيوب: `default=3200ms tv=5100ms(fail)`.
  final String probeTimings;
  final String report;
}

/// يُرمى عندما لا يكون محرك التنزيل متاحًا على الجهاز.
class YtdlpUnavailable implements Exception {
  const YtdlpUnavailable(this.message, {this.kind, this.engineLine});
  final String message;

  /// تصنيف الفشل من المحرك (REJECTED / TIMEOUT / NO_FORMATS / ...)، لو وصّل.
  final String? kind;

  /// آخر سطر من stderr المحرك: بيقول سبب الرفض بكلام yt-dlp نفسه.
  final String? engineLine;
  @override
  String toString() => message;
}

/// نوع الفشل اللي المحرك بيبعته في تفاصيل الخطأ، لو موجود.
/// آخر سطر من stderr المحرك، لو المحرك بعته.
String? _engineLine(PlatformException error) {
  final details = error.details;
  if (details is Map) {
    final line = details['engineLine'];
    if (line is String && line.trim().isNotEmpty) return line.trim();
  }
  return null;
}

String? _failureKind(PlatformException error) {
  final details = error.details;
  if (details is Map) {
    final kind = details['kind'];
    if (kind is String && kind.isNotEmpty) return kind;
  }
  if (error.code == 'NO_FORMATS') return 'NO_FORMATS';
  if (error.code == 'NO_NETWORK') return 'NO_NETWORK';
  return null;
}

/// جملة واحدة مفهومة لفشل تنزيل صف من رد InnerTube.
///
/// الأكواد دي جاية من `downloadMerged` في الـplugin: 403/410 على أي مسار،
/// دمج فشل، مفيش مساحة، إلغاء. الجمل هنا عربية بسيطة، والكود التقني بيقعد
/// في سطر الأثر بس.
String mergedDownloadMessage(String? code) {
  switch (code) {
    case 'TOKEN_BLOCKED':
      return 'الرابط ده انتهى. افتح الفيديو تاني وجرّب.';
    case 'MERGE_FAILED':
      return 'التنزيل خلص بس الملف ماجمعش. جرّب تاني.';
    case 'NO_AUDIO_STREAM':
      // الفيديو ده نزل من غير صوت، ومش بنحفظه ناقص. الطريق العملي:
      // جودة تانية، أو تنزيل الصوت لوحده.
      return 'الفيديو نزل من غير صوت، فمش هنحفظه ناقص. جرّب جودة تانية، '
          'أو نزّله كصوت.';
    case 'NO_SPACE':
      return 'مفيش مساحة كفاية على الجهاز.';
    case 'CANCELLED':
      return 'التنزيل اتوقف.';
    case 'BAD_ARGS':
      return 'الجودة دي مش جاهزة للتنزيل.';
    default:
      return 'مش قادر أنزّل الجودة دي دلوقتي. جرّب تاني.';
  }
}

/// الجسر الوحيد بين الواجهة والمحرك (youtubedl-android على جانب Kotlin).
///
/// كل الدوال تمر عبر قناة واحدة باسم safi/ytdlp، والتقدّم عبر قناة أحداث.
/// لو الإضافة غير موصولة بعد، يرجع الخدمة بيانات عرض معلّمة بـisDemo
/// بدل ما تنهار الواجهة.
/// نتيجة فتح ملف أو مجلد في تطبيق تاني، بسببها الحقيقي.
class OpenResult {
  const OpenResult({
    required this.ok,
    this.error = '',
    this.detail = '',
    this.where = '',
    this.via = '',
  });

  final bool ok;

  /// كود قصير من الكوتلن: no_app، no_uri، missing_file، no_folder_app…
  final String error;

  /// تفاصيل تقنية (الـmime، الحجم، المسار اللي اتجرّب).
  final String detail;

  /// المجلد اللي اتفتح فعلًا في سلسلة الاحتياط.
  final String where;
  final String via;

  factory OpenResult.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const OpenResult(ok: false, error: 'empty');
    return OpenResult(
      ok: map['ok'] == true,
      error: (map['err'] as String?) ?? '',
      detail: (map['detail'] as String?) ?? '',
      where: (map['where'] as String?) ?? '',
      via: (map['via'] as String?) ?? '',
    );
  }
}

class YtdlpService {
  YtdlpService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const MethodChannel _channel = MethodChannel('safi/ytdlp');
  static const MethodChannel _adminChannel = MethodChannel('safi/admin');
  static const EventChannel _progressChannel = EventChannel(
    'safi/ytdlp/progress',
  );

  bool _demo = false;
  bool get isDemo => _demo;

  Stream<Map<String, dynamic>> get progress => _progressChannel
      .receiveBroadcastStream()
      .map((event) => Map<String, dynamic>.from(event as Map));

  /// فحص المحرك مرة واحدة عند بدء التطبيق. ما بترميش أبدًا: أي فشل بيرجع
  /// نصّه في EngineStatus.error.
  Future<EngineStatus> engineCheck() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('engine');
      final ok = raw?['ok'] == true;
      if (ok) return const EngineStatus(ok: true);
      return EngineStatus(
        ok: false,
        error: (raw?['error'] as String?) ?? 'فشل غير معروف',
      );
    } on MissingPluginException {
      return const EngineStatus(
        ok: false,
        error: 'المحرك غير موصول في هذا البناء',
      );
    } catch (error) {
      return EngineStatus(ok: false, error: error.toString());
    }
  }

  // كاش الفحص: المفتاح معرّف الفيديو مش الرابط، عشان لينك المشاركة ولينك
  // المشاهدة لنفس الفيديو يبقوا نفس المدخل. وليه صلاحية: روابط التشغيل
  // والجودات بتتغيّر، فمش صح نفضل نستخدم نتيجة قديمة للأبد.
  final Map<String, _ProbeEntry> _probeCache = <String, _ProbeEntry>{};
  static const Duration _probeTtl = Duration(minutes: 30);
  static const int _probeCacheLimit = 40;

  /// وقت الفحص، بيتغيّر في الاختبارات بس.
  final DateTime Function() _clock;

  /// [clients] بيحدد مجموعة عملاء يوتيوب للمحاولة دي بس (إعادة استخراج
  /// محدودة). معاها بنتخطى الكاش، لأن المطلوب نتيجة من عميل تاني مش نفس
  /// النتيجة القديمة.
  /// فحص يوتيوب بالجافا: NewPipeExtractor بيقرأ الصفحة بنفسه، من غير
  /// بايثون ومن غير yt-dlp. بيرجّع null لو الرابط مش يوتيوب أو القراءة
  /// فشلت، وساعتها المسار العادي بيكمّل زي ما هو.
  Future<MediaInfo?> nativeProbe(String url) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'nativeProbe',
        <String, dynamic>{'url': url},
      );
      if (raw == null) return null;
      final media = _mediaFromMap(raw);
      if (media.formats.isEmpty) return null;
      _rememberProbe(probeCacheKey(url), media);
      return media;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<MediaInfo> probe(String url, {String? clients}) async {
    final key = probeCacheKey(url);
    final cached = _probeCache[key];
    if (clients == null &&
        cached != null &&
        _clock().difference(cached.at) < _probeTtl) {
      return cached.media;
    }
    try {
      final raw = await _channel
          .invokeMapMethod<String, dynamic>('probe', <String, dynamic>{
            'url': probeTargetUrl(url),
            if (clients != null && clients.isNotEmpty) 'clients': clients,
          });
      if (raw == null) {
        throw const YtdlpUnavailable('لم يرجع المحرك أي بيانات عن الرابط.');
      }
      final media = _mediaFromMap(raw);
      _rememberProbe(key, media);
      return media;
    } on MissingPluginException {
      _demo = true;
      return demoMedia(url);
    } on PlatformException catch (error) {
      throw YtdlpUnavailable(
        error.message ?? 'تعذّر قراءة الرابط.',
        kind: _failureKind(error),
        engineLine: _engineLine(error),
      );
    }
  }

  void _rememberProbe(String key, MediaInfo media) {
    final now = _clock();
    _probeCache.removeWhere(
      (_, entry) => now.difference(entry.at) >= _probeTtl,
    );
    if (_probeCache.length >= _probeCacheLimit) {
      // الأقدم بيخرج الأول: الترتيب هنا إدخال، والكاش صغير أصلًا.
      _probeCache.remove(_probeCache.keys.first);
    }
    _probeCache[key] = _ProbeEntry(media, now);
  }

  Future<String> startDownload({
    required String url,
    required FormatOption option,
    required String folder,
    bool wifiOnly = false,
    int? expectedBytes,
    String? stagingKey,
    bool resume = false,

    /// مشاهدة قبل التنزيل: نفس التنزيل والدمج، بس الملف بيفضل في الكاش
    /// وبيرجع مساره بدل ما يتنشر في الجاليري.
    bool prepareOnly = false,
    List<DownloadOption> extras = const <DownloadOption>[],

    /// الترجمة تتحط جوّه الفيديو بعد التنزيل (mov_text/MKV) بدل ملف جنبه.
    bool embedSubtitle = false,
  }) async {
    if (_demo) return 'demo-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final jobId = await _channel.invokeMethod<String>('download', {
        'url': url,
        'wifiOnly': wifiOnly,
        'expectedBytes': expectedBytes ?? option.sizeBytes,
        'mode': option.kind == FormatKind.audio ? 'audio' : 'video',
        'height': option.height,
        'formatId': option.formatId,
        'hasAudio': option.hasAudio,
        'audioFormat': option.audioFormat,
        'audioQuality': option.audioQuality,
        'folder': folder,
        'stagingKey': stagingKey,
        'resume': resume,
        'prepareOnly': prepareOnly,
        'embedSubtitle': embedSubtitle,
        'extraOptions': extras.map((option) => option.toJson()).toList(),
      });
      return jobId ?? 'job-unknown';
    } on MissingPluginException {
      _demo = true;
      return 'demo-${DateTime.now().millisecondsSinceEpoch}';
    } on PlatformException catch (error) {
      throw YtdlpUnavailable(error.message ?? 'تعذّر بدء التنزيل.');
    }
  }

  /// تنزيل صف جاي من رد InnerTube: مسار الفيديو ومسار الصوت، دمج بـffmpeg،
  /// ونشر في المكتبة (Movies/Safi أو Music/Safi).
  ///
  /// بيرجّع المسار المنشور. الفشل بيرمي [YtdlpUnavailable] بجملة عربية من
  /// [mergedDownloadMessage]، والكود التقني بيفضل في `kind` للأثر.
  Future<String> downloadMerged({
    required String videoUrl,
    String? audioUrl,
    required String title,
    required String quality,
    required String jobId,
    bool audio = false,
    String? pageUrl,
    int? height,
    String? subtitleLang,
    String userAgent = '',
    String clientSet = '',
    String clientTier = '',
    // رابط صورة الغلاف اللي الفحص رجّعه: المسار السريع مابينزّلش صورة
    // مع الملف، فالكوتلن بينزّلها بنفسه ويحفظها.
    String thumbUrl = '',
    bool fastPath = true,
    bool wifiOnly = false,
    int speedLimitKbps = 0,
  }) async {
    if (_demo) return 'demo-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final path = await _channel.invokeMethod<String>('downloadMerged', {
        'videoUrl': videoUrl,
        'audioUrl': audioUrl,
        'title': title,
        'quality': quality,
        'jobId': jobId,
        'audio': audio,
        // صفحة الفيديو: المحرك هو اللي بينزّل منها بنفسه.
        'pageUrl': pageUrl,
        'height': height,
        'subtitleLang': subtitleLang,
        // المسار السريع: الـUA اللي الرابط اتصدر عشانه وأصل الاستخراج.
        'userAgent': userAgent,
        'clientSet': clientSet,
        'clientTier': clientTier,
        'thumbUrl': thumbUrl,
        'fastPath': fastPath,
        'wifiOnly': wifiOnly,
        'speedLimitKbps': speedLimitKbps,
      });
      if (path == null || path.trim().isEmpty) {
        throw const YtdlpUnavailable(
          'التنزيل خلص بس الملف ماتحفظش. جرّب تاني.',
          kind: 'MERGE_FAILED',
        );
      }
      return path;
    } on MissingPluginException {
      _demo = true;
      return 'demo-${DateTime.now().millisecondsSinceEpoch}';
    } on PlatformException catch (error) {
      throw YtdlpUnavailable(
        mergedDownloadMessage(error.code),
        kind: error.code,
      );
    }
  }

  /// عناصر playlist أو قناة، بنفس أسلوب البحث: `--flat-playlist` على
  /// `searchWorker` عشان التنزيلات الشغّالة ماتوقفش القايمة.
  Future<PlaylistInfo> playlist(String url, {int limit = 200}) async {
    if (_demo) return const PlaylistInfo(title: 'عرض', items: <PlaylistItem>[]);
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('playlist', {
        'url': url,
        'limit': limit,
      });
      if (raw == null) {
        throw const YtdlpUnavailable('القائمة مارجّعتش أي حاجة.');
      }
      if (raw['ok'] != true) {
        throw YtdlpUnavailable(
          (raw['error'] as String?) ?? 'تعذّر قراءة القائمة.',
        );
      }
      final list = raw['items'] as List<dynamic>? ?? const [];
      return PlaylistInfo(
        title: (raw['title'] as String?)?.trim().isNotEmpty == true
            ? raw['title'] as String
            : 'قائمة',
        items: list
            .whereType<Map>()
            .map(
              (entry) => PlaylistItem.fromMap(Map<String, dynamic>.from(entry)),
            )
            .toList(),
      );
    } on MissingPluginException {
      throw const YtdlpUnavailable('المحرك غير موصول في هذا البناء.');
    } on PlatformException catch (error) {
      throw YtdlpUnavailable(error.message ?? 'تعذّر قراءة القائمة.');
    }
  }

  /// بحث جوّه يوتيوب. بيرمي YtdlpUnavailable برسالة عربية لو فشل.
  Future<List<SearchResult>> search(String query, {int limit = 10}) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('search', {
        'query': query,
        'limit': limit,
      });
      if (raw == null) throw const YtdlpUnavailable('البحث مارجّعش أي نتيجة.');
      if (raw['ok'] != true) {
        throw YtdlpUnavailable((raw['error'] as String?) ?? 'تعذّر البحث.');
      }
      final list = raw['results'] as List<dynamic>? ?? const [];
      return list
          .whereType<Map>()
          .map(
            (entry) => SearchResult.fromMap(Map<String, dynamic>.from(entry)),
          )
          .toList();
    } on MissingPluginException {
      throw const YtdlpUnavailable('المحرك غير موصول في هذا البناء.');
    } on PlatformException catch (error) {
      throw YtdlpUnavailable(error.message ?? 'تعذّر البحث.');
    }
  }

  /// بينزّل أحدث إصدار مستقر من yt-dlp ويستبدل اللي جوّه التطبيق.
  /// مفيش نسبة تقدّم من المكتبة، فالعملية بترجع كاملة في الآخر.
  Future<EngineUpdate> updateEngine() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'updateEngine',
      );
      if (raw == null) {
        return const EngineUpdate(ok: false, error: 'المحرك مارجّعش أي نتيجة.');
      }
      return EngineUpdate(
        ok: raw['ok'] == true,
        status: raw['status'] as String?,
        version: raw['version'] as String?,
        error: raw['error'] as String?,
      );
    } on MissingPluginException {
      return const EngineUpdate(
        ok: false,
        error: 'المحرك غير موصول في هذا البناء',
      );
    } on PlatformException catch (error) {
      return EngineUpdate(
        ok: false,
        error: error.message ?? 'تعذّر تحديث المحرك.',
      );
    }
  }

  /// رقم إصدار التطبيق اللي شغّال، اللي بيتقارن بيه التحديث.
  Future<int> appVersionCode() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('appInfo');
      final code = raw?['versionCode'];
      return code is num ? code.toInt() : 0;
    } catch (_) {
      return 0;
    }
  }

  Future<String> appVersionName() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('appInfo');
      final name = raw?['versionName'] as String?;
      return name == null || name.isEmpty ? '' : name;
    } catch (_) {
      return '';
    }
  }

  /// بينزّل نسخة التحديث ويسلّمها لمثبّت النظام.
  ///
  /// بيرجّع "installing" لو شاشة التثبيت فتحت، و"permission" لو النظام محتاج
  /// إذن «تثبيت تطبيقات غير معروفة» (التطبيق بيفتح شاشة السماح والتثبيت بيكمّل
  /// لوحده بعد الرجوع)، وأي حاجة تانية معناها فشل.
  Future<String> installApk(String url) async {
    try {
      return await _channel.invokeMethod<String>('installApk', {'url': url}) ??
          'failed';
    } on PlatformException {
      return 'failed';
    } on MissingPluginException {
      return 'failed';
    }
  }

  /// فتح الملف اللي خلص في تطبيق المشاهدة أو الموسيقى. بيرجّع false لو
  /// الملف مش موجود في MediaStore.
  /// نتيجة محاولة فتح ملف أو مجلد في تطبيق تاني.
  ///
  /// قبل كده كانت bool، فكل فشل بيقول نفس الجملة («مش لاقي تطبيق») حتى لو
  /// السبب إن الملف نفسه اتمسح أو المسار مش مقروء. الكوتلن بيرجّع err و
  /// detail، والواجهة بتقول سبب حقيقي.
  Future<OpenResult> openFile(String path, {required bool isAudio}) async {
    if (_demo) return const OpenResult(ok: true);
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('openFile', {
        'path': path,
        'isAudio': isAudio,
      });
      return OpenResult.fromMap(raw);
    } on MissingPluginException {
      return const OpenResult(ok: false, error: 'no_plugin');
    } catch (error) {
      return OpenResult(ok: false, error: 'exception', detail: '$error');
    }
  }

  /// مشاركة الملف مع تطبيق تاني.
  /// مشاركة نص جاهز (تقرير الأدمن) بشيت المشاركة بتاع النظام.
  Future<bool> shareText(String text) async {
    try {
      return await _channel.invokeMethod<bool>('shareText', {'text': text}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// منتقي مجلد التنزيل: بيرجّع المسار اللي المستخدم اختاره، أو null.
  Future<String?> pickDownloadFolder() async {
    try {
      const channel = MethodChannel('safi/folder');
      final raw = await channel.invokeMethod<String>('pick');
      final value = (raw ?? '').trim();
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  /// الرجوع للمسار الافتراضي: بيمسح شجرة SAF المحفوظة، فالنشر بيرجع
  /// لـMediaStore (Movies/Safi و Music/Safi).
  Future<bool> resetDownloadFolder() async {
    try {
      const channel = MethodChannel('safi/folder');
      return await channel.invokeMethod<bool>('reset') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// المسار المختار دلوقتي (من الصلاحية المحفوظة)، أو null للافتراضي.
  Future<String?> currentDownloadFolder() async {
    try {
      const channel = MethodChannel('safi/folder');
      final raw = await channel.invokeMethod<String>('current');
      final value = (raw ?? '').trim();
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  /// نوع الشبكة: wifi / mobile / none. لو القناة مش موجودة بنرجّع wifi
  /// (ما نمنعش تنزيل بسبب سؤال فشل).
  Future<String> networkType() async {
    try {
      final raw = await _channel.invokeMethod<String>('networkType');
      final value = (raw ?? '').trim();
      return value.isEmpty ? 'wifi' : value;
    } catch (_) {
      return 'wifi';
    }
  }

  /// مشاركة الملف: بيرجّع نتيجة فيها السبب مش بوليان.
  Future<ShareOutcome> shareFile(String path, {required bool isAudio}) async {
    try {
      final raw = await _channel.invokeMethod<Object>('shareFile', {
        'path': path,
        'isAudio': isAudio,
      });
      return ShareOutcome.fromRaw(raw);
    } on PlatformException catch (error) {
      return ShareOutcome(ok: false, err: 'error', detail: error.code);
    } catch (error) {
      return ShareOutcome(ok: false, err: 'error', detail: '$error');
    }
  }

  /// مسار الملف الحقيقي لمرجع content://، أو null لو مش متاح (SAF).
  Future<String?> resolvePath(String path) async {
    try {
      return await _channel.invokeMethod<String>('resolvePath', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// الملف موجود؟ بيتفهم content:// والمسار النسبي كمان، وبيرجّع null لو
  /// الفحص نفسه مش قادر يتم.
  Future<bool?> fileExists(String path) async {
    try {
      return await _channel.invokeMethod<bool>('fileExists', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// صورة من الملف المحلي (أول فريم)، أو null.
  Future<String?> videoThumbnail(String path) async {
    try {
      return await _channel.invokeMethod<String>('videoThumbnail', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// تشخيص كامل للجهاز (إصدار المحرك، ffmpeg، المساحة، آخر محاولة).
  Future<Diagnostics?> diagnostics() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'diagnostics',
      );
      if (raw == null) return null;
      String text(String key) {
        final value = raw[key];
        return value is String ? value : '';
      }

      return Diagnostics(
        prepareTimings: (raw['prepareTimings'] as String?) ?? '',
        playTraceNative: (raw['playTraceNative'] as String?) ?? '',
        ytdlp: (raw['ytdlp'] as String?)?.trim(),
        ffmpegBinary: raw['ffmpegBinary'] == true,
        ffmpegDir: raw['ffmpegDir'] == true,
        ffmpegBinList: text('ffmpegBinList'),
        freeBytes: (raw['freeBytes'] as num?)?.toInt() ?? -1,
        stagingPath: text('stagingPath'),
        lastStage: text('lastStage'),
        lastSelector: text('lastSelector'),
        lastError: text('lastError'),
        probeTimings: text('probeTimings'),
        report: text('report'),
      );
    } catch (_) {
      return null;
    }
  }

  /// بيصدّر التقرير لملف في Downloads ويرجّع مساره.
  Future<String?> exportDiagnostics() async {
    try {
      return await _channel.invokeMethod<String>('exportDiagnostics');
    } catch (_) {
      return null;
    }
  }

  /// تأكيد صاحب الجهاز بقفل الشاشة قبل ما صفحة الأدمن تفتح.
  Future<bool> confirmAdmin() async {
    try {
      return await _adminChannel.invokeMethod<bool>('confirm') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// تسخين المحرك: python وffmpeg بيتجهزوا في الخلفية قبل أول تنزيل،
  /// فالصف مابيقعدش على 0% مستني التهيئة. الفشل بيتسكت عنه: التنزيل
  /// نفسه بيعيد المحاولة.
  Future<void> warmEngine() async {
    if (_demo) return;
    try {
      await _channel.invokeMethod<bool>('warmup');
    } catch (_) {
      // مش مشكلة: `download` بينادي نفس التهيئة.
    }
  }

  /// حفظ نص كامل كملف `text/plain` في Documents/Safi. بيرجّع الـcontent
  /// URI أو null لو فشل (الفيديو مش بيقف على ده).
  Future<String?> publishText({required String name, required String text}) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<String>(
        'publishText',
        <String, dynamic>{'name': name, 'text': text},
      );
      return raw == null || raw.isEmpty ? null : raw;
    } catch (_) {
      return null;
    }
  }

  /// نص كامل في مجلد النص المختار (SAF) أو الافتراضي.
  ///
  /// بيرجّع {ok: مسار أو '', err: '', dir: مجلد}. `err` بقيمة `revoked`
  /// معناها إن صلاحية المجلد اتشالت: المستخدم بيتقاله بالعربي، ومفيش كتابة
  /// في مكان تاني من وراه.
  Future<Map<String, String>?> publishTextTo({
    required String name,
    required String text,
  }) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'publishTextTo',
        <String, dynamic>{'name': name, 'text': text},
      );
      if (raw == null) return null;
      return raw.map((key, value) => MapEntry('$key', '$value'));
    } catch (_) {
      return null;
    }
  }

  /// المساحة الفاضية بالبايت (المجلد اللي بنكتب فيه). null = مش معروف.
  Future<int?> freeSpaceBytes() async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>('storage');
      if (raw == null) return null;
      final free = raw['free'];
      if (free is int) return free;
      if (free is num) return free.toInt();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// منتقي مجلد النص: بيرجّع المسار اللي المستخدم اختاره، أو null.
  Future<String?> pickTextFolder() async {
    try {
      const channel = MethodChannel('safi/textfolder');
      final raw = await channel.invokeMethod<String>('pick');
      final value = (raw ?? '').trim();
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  /// الرجوع لمجلد النص الافتراضي (Documents/Safi/الترجمات).
  Future<bool> resetTextFolder() async {
    try {
      const channel = MethodChannel('safi/textfolder');
      return await channel.invokeMethod<bool>('reset') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// المجلد المختار للنص دلوقتي، أو null للافتراضي.
  Future<String?> currentTextFolder() async {
    try {
      const channel = MethodChannel('safi/textfolder');
      final raw = await channel.invokeMethod<String>('current');
      final value = (raw ?? '').trim();
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  /// قص مقطع من فيديو منزّل. بيرجّع {ok, err, detail, mode, videoPath}.
  ///
  /// النسخ بلا إعادة ترميز الأول (mode=copy)، وإعادة ترميز دقيقة لو النسخ
  /// طلع مقطوع (mode=encode).
  /// عرض وطول أول ستريم صورة في الملف (ffprobe).
  ///
  /// الكابشن المرسوم بيتعمل بمقاس الإطار بالظبط، مش بنسبة مخمّنة.
  Future<Map<String, int>?> videoSize(String path) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'videoSize',
        <String, dynamic>{'path': path},
      );
      if (raw is Map) {
        final width = (raw['width'] as num?)?.toInt() ?? 0;
        final height = (raw['height'] as num?)?.toInt() ?? 0;
        if (width > 0 && height > 0) {
          return <String, int>{'width': width, 'height': height};
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// مدة الملف بالثواني (ffprobe). null معناها إننا ماعرفناش نقيس.
  Future<int?> fileDurationSeconds(String path) async {
    try {
      return await _channel.invokeMethod<int>('fileDurationSeconds', <String, dynamic>{
        'path': path,
      });
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>?> trimVideo({
    required String videoPath,
    required int startSeconds,
    required int endSeconds,
    String jobId = '',
    // القص الدقيق: بيتطلب لما يكون في ترجمة هتظهر على المقطع. النسخ على
    // حدود keyframe بيبدأ قبل الوقت المطلوب بشوية، والكيوات بتتزح على الوقت
    // المطلوب، فالترجمة كانت بتطلع بدري. إعادة الترميز بتبدأ من المكان
    // بالظبط، فمفيش فرق يتزح.
    bool accurate = false,
  }) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>('trimVideo', {
        'videoPath': videoPath,
        'startSeconds': startSeconds,
        'endSeconds': endSeconds,
        'accurate': accurate,
        // رقم الصف: القص الطويل بيبعت تقدّم حقيقي على الأحداث، والحدث من
        // غير الرقم ده كان بيضيع.
        'jobId': jobId,
      });
      if (raw is Map) {
        return <String, String>{
          'ok': '${raw['ok'] ?? '0'}',
          'err': '${raw['err'] ?? '-'}',
          'detail': '${raw['detail'] ?? '-'}',
          'mode': '${raw['mode'] ?? '-'}',
          'videoPath': '${raw['videoPath'] ?? ''}',
          'durIn': '${raw['durIn'] ?? '-'}',
          'durOut': '${raw['durOut'] ?? '-'}',
          'replaced': '${raw['replaced'] ?? '-'}',
        };
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// تنضيف بقايا الشغل المؤقت عند بدء التطبيق (مانيفستات، مجلدات إظهار).
  /// بيرجّع عدد العناصر اللي اتشالت، والفشل مش مهم.
  Future<int> cleanupTemp() async {
    if (_demo) return 0;
    try {
      return await _channel.invokeMethod<int>('cleanupTemp') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// قراءة ملف نصي: مسار عادي أو content URI من MediaStore.
  Future<String?> readTextFile(String path) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<String>(
        'readTextFile',
        <String, dynamic>{'path': path},
      );
      return raw == null || raw.isEmpty ? null : raw;
    } catch (_) {
      return null;
    }
  }

  /// فتح ملف نصي في تطبيق المستخدم (ACTION_VIEW على text/plain).
  Future<OpenResult> openTextFile(String path) async {
    if (_demo) return const OpenResult(ok: true);
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'openTextFile',
        <String, dynamic>{'path': path},
      );
      return OpenResult.fromMap(raw);
    } on MissingPluginException {
      return const OpenResult(ok: false, error: 'no_plugin');
    } catch (error) {
      return OpenResult(ok: false, error: 'exception', detail: '$error');
    }
  }

  Future<String?> engineVersion() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'engineVersion',
      );
      final version = raw?['version'] as String?;
      return version == null || version.isEmpty ? null : version;
    } catch (_) {
      return null;
    }
  }

  /// موديل الجهاز وإصدار أندرويد، لتقرير الخطأ. بتتقرأ مرة واحدة.
  Future<String> deviceLabel() async {
    if (_deviceLabel != null) return _deviceLabel!;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('deviceInfo');
      final model = (raw?['model'] as String?)?.trim() ?? '';
      final android = (raw?['android'] as String?)?.trim() ?? '';
      _deviceLabel = [
        if (model.isNotEmpty) model,
        if (android.isNotEmpty) 'أندرويد $android',
      ].join(' · ');
      if (_deviceLabel!.isEmpty) _deviceLabel = 'جهاز غير معروف';
    } catch (_) {
      _deviceLabel = 'جهاز غير معروف';
    }
    return _deviceLabel!;
  }

  String? _deviceLabel;

  /// إيقاف مؤقت: بيوقف العملية ويسيب مجلد التنزيل المؤقت مكانه، عشان
  /// التكميل يكمّل من نفس النقطة بدل ما يبدأ من الأول.
  Future<void> pause(String jobId) async {
    if (_demo) return;
    try {
      await _channel.invokeMethod<void>('pause', {'jobId': jobId});
    } on MissingPluginException {
      // المحرك غير موصول: مفيش عملية نشطة أصلًا.
    }
  }

  Future<void> cancel(String jobId) async {
    if (_demo) return;
    try {
      await _channel.invokeMethod<void>('cancel', {'jobId': jobId});
    } on MissingPluginException {
      // المحرك غير موصول: مفيش عملية نشطة أصلًا.
    }
  }

  Future<String> defaultFolder() async {
    if (_demo) return 'Download/Safi';
    try {
      final folder = await _channel.invokeMethod<String>('defaultFolder');
      return folder ?? 'Download/Safi';
    } on MissingPluginException {
      _demo = true;
      return 'Download/Safi';
    }
  }

  /// فتح مجلد الملفات في تطبيق الملفات: Movies/Safi للفيديو أو Music/Safi
  /// للصوت. بيرجّع false لو مفيش تطبيق على الجهاز بيفتح المجلد.
  /// فتح مجلد في تطبيق الملفات. [target] بيحدد المجلد:
  /// 'transcripts' لمجلد الترجمات، 'documents' لـDocuments/Safi، وفاضي
  /// معناه مجلد الوسائط حسب نوع الملف. الكوتلن بيمشي في سلسلة احتياطية
  /// وبيرجّع المجلد اللي اتفتح فعلًا.
  /// بينقل ملفات النسخ القديمة لمجلد «Safi» ويرجّع خريطة
  /// «المسار القديم ← الجديد» عشان السجل يتصلّح. فشلها مش مشكلة.
  Future<Map<String, String>> migrateLayout() async {
    if (_demo) return const <String, String>{};
    try {
      final raw = await _channel.invokeListMethod<dynamic>('migrateLayout');
      final moved = <String, String>{};
      for (final entry in raw ?? const <dynamic>[]) {
        if (entry is Map && entry['old'] is String && entry['new'] is String) {
          moved[entry['old'] as String] = entry['new'] as String;
        }
      }
      return moved;
    } catch (_) {
      return const <String, String>{};
    }
  }

  Future<OpenResult> openFolder({
    required bool isAudio,
    String target = '',
  }) async {
    if (_demo) return const OpenResult(ok: true);
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('openFolder', {
        'isAudio': isAudio,
        'target': target,
      });
      return OpenResult.fromMap(raw);
    } on MissingPluginException {
      return const OpenResult(ok: false, error: 'no_plugin');
    } catch (error) {
      return OpenResult(ok: false, error: 'exception', detail: '$error');
    }
  }

  /// مكان الحفظ الحقيقي للفيديو والصوت، عشان الواجهة تقول المكان الصح.
  Future<SaveFolders> saveFolders() async {
    if (_demo) return SaveFolders.fallback;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'saveFolders',
      );
      final video = raw?['video'];
      final audio = raw?['audio'];
      if (video is String &&
          audio is String &&
          video.isNotEmpty &&
          audio.isNotEmpty) {
        return SaveFolders(video: video, audio: audio);
      }
      return SaveFolders.fallback;
    } catch (_) {
      return SaveFolders.fallback;
    }
  }

  /// ترجمة اتكتبت في مساحة التطبيق: بتتنشر جنب الفيديو في Movies/Safi.
  /// بترجّع المسار اللي اتحفظ بيه، أو null لو ماقدرتش.
  /// بيلغي الفحص الشغّال (أحدث فحص بس). البحث والفحص بيقفلوا العملية اللي
  /// شغّالة دلوقتي، والتنزيلات مابتتأثرش.
  Future<void> cancelProbe() async {
    if (_demo) return;
    try {
      await _channel.invokeMethod<void>('cancelProbe');
    } catch (_) {
      // القناة مش موجودة أو الفحص خلص لوحده: مفيش حاجة نعملها.
    }
  }

  /// استخراج الصوت من فيديو نزّلناه بنفسنا (مسار سريع): ffmpeg محلي فقط.
  /// نقل ملف لخزنة التطبيق: نسخة خاصة + إخفاء من الجاليري والتنزيلات.
  Future<Map<String, String>?> vaultMove({
    required String path,
    required bool isAudio,
  }) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'vaultMove',
        <String, dynamic>{'path': path, 'isAudio': isAudio},
      );
      if (raw is Map) {
        return <String, String>{
          'ok': '${raw['ok'] ?? '0'}',
          'err': '${raw['err'] ?? '-'}',
          'path': '${raw['path'] ?? ''}',
          'deleted': '${raw['deleted'] ?? '-'}',
        };
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// رجوع الملف من الخزنة للمكتبة والجاليري.
  Future<Map<String, String>?> vaultRestore({
    required String path,
    required bool isAudio,
  }) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'vaultRestore',
        <String, dynamic>{'path': path, 'isAudio': isAudio},
      );
      if (raw is Map) {
        return <String, String>{
          'ok': '${raw['ok'] ?? '0'}',
          'err': '${raw['err'] ?? '-'}',
          'path': '${raw['path'] ?? ''}',
        };
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>?> extractAudio({
    required String videoPath,
    required String name,
  }) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'extractAudio',
        <String, dynamic>{'videoPath': videoPath, 'name': name},
      );
      if (raw is Map) {
        return <String, String>{
          'ok': '${raw['ok'] ?? '0'}',
          'err': '${raw['err'] ?? '-'}',
          'path': '${raw['path'] ?? ''}',
        };
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// إظهار الترجمة في الصورة: إعادة ترميز كاملة، فبترجع مرحلة الفشل لو فشلت.
  Future<Map<String, String>?> burnSubtitles({
    required String videoPath,
    required String assText,
    required String language,
    int? height,
    // ملف الصور المرسومة (كابشن بزوايا مدورة). فاضي = الإظهار بمسار ass.
    String captionsList = '',
  }) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'burnSubtitles',
        <String, dynamic>{
          'videoPath': videoPath,
          'assText': assText,
          'language': language,
          'captionsList': captionsList,
          // الدقة المختارة: بيحدد معدل بت المشفّر الصلب (mediacodec
          // مابياخدش crf)، وبتتسجل في BURN_ENC.
          'height': height ?? 0,
        },
      );
      if (raw is Map) {
        return <String, String>{
          'ok': '${raw['ok'] ?? '0'}',
          'err': '${raw['err'] ?? '-'}',
          'detail': '${raw['detail'] ?? '-'}',
          'videoPath': '${raw['videoPath'] ?? ''}',
        };
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// إلغاء إظهار شغّال.
  Future<void> cancelBurn() async {
    if (_demo) return;
    try {
      await _channel.invokeMethod<void>('cancelBurn');
    } catch (_) {
      // مفيش إظهار شغّال: مفيش حاجة نعملها.
    }
  }

  /// نشر ملف نزّلناه بنفسنا (مسار سريع: فيسبوك/تيك توك) في مكتبة الجهاز.
  Future<String?> publishFile({
    required String path,
    bool isAudio = false,
  }) async {
    if (_demo) return null;
    try {
      return await _channel.invokeMethod<String>(
        'publishFile',
        <String, dynamic>{'path': path, 'isAudio': isAudio},
      );
    } catch (_) {
      return null;
    }
  }

  /// دمج ملف ترجمة جوّه فيديو منزّل خلاص (mov_text). بيرجّع مسار الفيديو
  /// لو الدمج نجح، وnull لو فشل — والأصل بيفضل سليم في الحالتين.
  Future<Map<String, String>?> embedSidecar({
    required String videoPath,
    required String subtitlePath,
    required String language,
  }) async {
    if (_demo) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'embedSidecar',
        <String, dynamic>{
          'videoPath': videoPath,
          'subtitlePath': subtitlePath,
          'language': language,
        },
      );
      if (raw is Map) {
        // `ok` و`err` و`detail` لازم يوصلوا زي ما هما: قبل كده كانوا
        // بيتشالوا هنا، فكل دمج ناجح كان بيتقري في الواجهة كفشل
        // (err=failed) والمسار الجديد بيتحط في الزبالة.
        return <String, String>{
          'ok': '${raw['ok'] ?? '0'}',
          'err': '${raw['err'] ?? '-'}',
          'detail': '${raw['detail'] ?? '-'}',
          // اسم المكتبة الناقصة لو الفشل من اللينكر: من غيره التشخيص بيقف
          // عند «فشل» من غير سبب.
          'linkLib': '${raw['linkLib'] ?? '-'}',
          'videoPath': '${raw['videoPath'] ?? ''}',
          'videoStem': '${raw['videoStem'] ?? ''}',
          'subtitlePath': '${raw['subtitlePath'] ?? ''}',
        };
      }
      // توافق مع الرد القديم (مسار واحد) لو النسخة الأصلية هي اللي ردت.
      if (raw is String && raw.isNotEmpty) {
        return <String, String>{
          'ok': '1',
          'err': '-',
          'detail': '-',
          'videoPath': raw,
          'videoStem': '',
          'subtitlePath': '',
        };
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> publishSubtitle({
    required String path,
    String mime = 'application/x-subrip',

    /// اسم ملف الفيديو المحفوظ فعلًا: الترجمة بتاخد نفس الاسم عشان أي
    /// مشغّل يلاقيها، حتى لو MediaStore غيّر اسم الفيديو (« (1)» مثلًا).
    String? videoName,
  }) async {
    if (_demo) return null;
    try {
      return await _channel.invokeMethod<String>(
        'publishSubtitle',
        <String, dynamic>{
          'path': path,
          'mime': mime,
          'videoName': ?videoName,
        },
      );
    } catch (_) {
      return null;
    }
  }

  MediaInfo _mediaFromMap(Map<String, dynamic> raw) {
    final formats = <FormatOption>[];
    for (final entry in (raw['formats'] as List<dynamic>? ?? const [])) {
      final map = Map<String, dynamic>.from(entry as Map);
      formats.add(
        FormatOption(
          id: map['id'] as String? ?? '',
          label: map['label'] as String? ?? '',
          sub: map['sub'] as String? ?? '',
          kind: map['kind'] == 'audio' ? FormatKind.audio : FormatKind.video,
          sizeBytes: (map['sizeBytes'] as num?)?.toInt(),
          height: (map['height'] as num?)?.toInt(),
          formatId: map['formatId'] as String?,
          audioFormat: map['audioFormat'] as String?,
          audioQuality: map['audioQuality'] as String?,
          hasAudio: map['hasAudio'] == true,
          playUrl: (map['playUrl'] as String?)?.isEmpty == true
              ? null
              : map['playUrl'] as String?,
          codec: (map['vcodec'] ?? map['codec'] ?? '').toString(),
        ),
      );
    }
    final uploader = raw['uploader'] as String? ?? '';
    final source = raw['source'] as String? ?? '';
    final duration = (raw['durationSeconds'] as num?)?.toInt() ?? 0;
    return MediaInfo(
      // عنوان الصفحة مش اسم الفيديو: عدّادات ورابط بيتشالوا هنا مرة واحدة،
      // فكل الشاشات بتشوف اسم حقيقي.
      title: cleanMediaTitle(
        raw['title'] as String?,
        uploader: uploader,
        source: source,
        durationSeconds: duration,
      ),
      uploader: uploader,
      source: source,
      durationSeconds: duration,
      thumbnailUrl: raw['thumbnailUrl'] as String?,
      formats: formats,
      limited: raw['limited'] == true,
      subtitles:
          subtitleTracksFromPayload(raw['subtitles']) ??
          const <SubtitleTrack>[],
      // مفتاح غايب (نسخة أقدم من المحرك) = اعتبر الإجابة نهائية زي الأول.
      captionsChecked: raw['captionsChecked'] != false,
      // أصل الاستخراج: أي مجموعة عملاء جابته، وهل هي المفضّلة ولا البديلة.
      clientSet: raw['client'] as String? ?? '',
      clientTier: raw['clientTier'] as String? ?? '',
    );
  }

  /// بيانات عرض ثابتة، بتظهر بس لما المحرك مش موصول.
  MediaInfo demoMedia(String url) {
    final source =
        Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? 'archive.org';
    return MediaInfo(
      title: 'Big Buck Bunny - فيلم قصير',
      uploader: source,
      source: source,
      durationSeconds: 596,
      isDemo: true,
      formats: const [
        FormatOption(
          id: 'mp3-320',
          label: 'MP3 320',
          sub: '22.8 م.ب',
          kind: FormatKind.audio,
          sizeBytes: 23907532,
          audioFormat: 'mp3',
          audioQuality: '320',
        ),
        FormatOption(
          id: 'mp3-192',
          label: 'MP3 192',
          sub: '13.7 م.ب',
          kind: FormatKind.audio,
          sizeBytes: 14365158,
          audioFormat: 'mp3',
          audioQuality: '192',
        ),
        FormatOption(
          id: 'mp3-128',
          label: 'MP3 128',
          sub: '9.1 م.ب',
          kind: FormatKind.audio,
          sizeBytes: 9541888,
          audioFormat: 'mp3',
          audioQuality: '128',
        ),
        FormatOption(
          id: 'm4a',
          label: 'M4A',
          sub: 'بدون تحويل',
          kind: FormatKind.audio,
          audioFormat: 'm4a',
          audioQuality: '0',
        ),
        FormatOption(
          id: '1080',
          label: '1080p',
          sub: '59.0 م.ب',
          kind: FormatKind.video,
          sizeBytes: 61878609,
          height: 1080,
        ),
        FormatOption(
          id: '720',
          label: '720p',
          sub: '32.4 م.ب',
          kind: FormatKind.video,
          sizeBytes: 33973862,
          height: 720,
        ),
        FormatOption(
          id: '480',
          label: '480p',
          sub: '18.2 م.ب',
          kind: FormatKind.video,
          sizeBytes: 19084083,
          height: 480,
        ),
        FormatOption(
          id: '360',
          label: '360p',
          sub: '9.4 م.ب',
          kind: FormatKind.video,
          sizeBytes: 9856614,
          height: 360,
        ),
        FormatOption(
          id: '240',
          label: '240p',
          sub: '4.1 م.ب',
          kind: FormatKind.video,
          sizeBytes: 4299162,
          height: 240,
        ),
        FormatOption(
          id: '144',
          label: '144p',
          sub: '2.3 م.ب',
          kind: FormatKind.video,
          sizeBytes: 2411725,
          height: 144,
        ),
      ],
    );
  }
}

/// مدخل في كاش الفحص: البيانات ووقت الفحص، عشان نعرف امتى يبقى قديم.
class _ProbeEntry {
  _ProbeEntry(this.media, this.at);

  final MediaInfo media;
  final DateTime at;
}
