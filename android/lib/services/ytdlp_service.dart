import 'package:flutter/services.dart';

import '../models/models.dart';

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

  static const SaveFolders fallback = SaveFolders(video: 'Movies/Safi', audio: 'Music/Safi');
}

/// المساحة على الجهاز، بالبايت.
class StorageSpace {
  const StorageSpace({required this.freeBytes, required this.totalBytes});

  final int freeBytes;
  final int totalBytes;

  /// القيمة اللي بنستعملها لما القراءة تفشل.
  static const StorageSpace unknown = StorageSpace(freeBytes: 0, totalBytes: 0);

  bool get isKnown => totalBytes > 0;

  /// نسبة المستخدم من المساحة الكلية، بين ٠ و١.
  double get usedFraction {
    if (totalBytes <= 0) return 0;
    final used = (totalBytes - freeBytes) / totalBytes;
    return used.isFinite ? used.clamp(0.0, 1.0).toDouble() : 0;
  }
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

/// يُرمى عندما لا يكون محرك التنزيل متاحًا على الجهاز.
class YtdlpUnavailable implements Exception {
  const YtdlpUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// الجسر الوحيد بين الواجهة والمحرك (youtubedl-android على جانب Kotlin).
///
/// كل الدوال تمر عبر قناة واحدة باسم safi/ytdlp، والتقدّم عبر قناة أحداث.
/// لو الإضافة غير موصولة بعد، يرجع الخدمة بيانات عرض معلّمة بـisDemo
/// بدل ما تنهار الواجهة.
class YtdlpService {
  YtdlpService();

  static const MethodChannel _channel = MethodChannel('safi/ytdlp');
  static const EventChannel _progressChannel = EventChannel('safi/ytdlp/progress');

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
      return EngineStatus(ok: false, error: (raw?['error'] as String?) ?? 'فشل غير معروف');
    } on MissingPluginException {
      return const EngineStatus(ok: false, error: 'المحرك غير موصول في هذا البناء');
    } catch (error) {
      return EngineStatus(ok: false, error: error.toString());
    }
  }

  Future<MediaInfo> probe(String url, {bool blockSites = true}) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'probe',
        {'url': url, 'blockSites': blockSites},
      );
      if (raw == null) {
        throw const YtdlpUnavailable('لم يرجع المحرك أي بيانات عن الرابط.');
      }
      return _mediaFromMap(raw);
    } on MissingPluginException {
      _demo = true;
      return demoMedia(url);
    } on PlatformException catch (error) {
      throw YtdlpUnavailable(error.message ?? 'تعذّر قراءة الرابط.');
    }
  }

  Future<String> startDownload({
    required String url,
    required FormatOption option,
    required String folder,
    bool wifiOnly = false,
    bool blockSites = true,
    int? expectedBytes,
    String? stagingKey,
    bool resume = false,
    List<DownloadOption> extras = const <DownloadOption>[],
  }) async {
    if (_demo) return 'demo-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final jobId = await _channel.invokeMethod<String>('download', {
        'url': url,
        'wifiOnly': wifiOnly,
        'blockSites': blockSites,
        'expectedBytes': expectedBytes ?? option.sizeBytes,
        'mode': option.kind == FormatKind.audio ? 'audio' : 'video',
        'height': option.height,
        'formatId': option.formatId,
        'audioFormat': option.audioFormat,
        'audioQuality': option.audioQuality,
        'folder': folder,
        'stagingKey': stagingKey,
        'resume': resume,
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

  /// عناصر playlist أو قناة، بنفس أسلوب البحث: `--flat-playlist` على
  /// `searchWorker` عشان التنزيلات الشغّالة ماتوقفش القايمة.
  Future<PlaylistInfo> playlist(String url, {int limit = 200}) async {
    if (_demo) return const PlaylistInfo(title: 'عرض', items: <PlaylistItem>[]);
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('playlist', {
        'url': url,
        'limit': limit,
      });
      if (raw == null) throw const YtdlpUnavailable('القائمة مارجّعتش أي حاجة.');
      if (raw['ok'] != true) {
        throw YtdlpUnavailable((raw['error'] as String?) ?? 'تعذّر قراءة القائمة.');
      }
      final list = raw['items'] as List<dynamic>? ?? const [];
      return PlaylistInfo(
        title: (raw['title'] as String?)?.trim().isNotEmpty == true
            ? raw['title'] as String
            : 'قائمة',
        items: list
            .whereType<Map>()
            .map((entry) => PlaylistItem.fromMap(Map<String, dynamic>.from(entry)))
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
          .map((entry) => SearchResult.fromMap(Map<String, dynamic>.from(entry)))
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
      final raw = await _channel.invokeMapMethod<String, dynamic>('updateEngine');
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
      return const EngineUpdate(ok: false, error: 'المحرك غير موصول في هذا البناء');
    } on PlatformException catch (error) {
      return EngineUpdate(ok: false, error: error.message ?? 'تعذّر تحديث المحرك.');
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
  Future<bool> installApk(String url) async {
    try {
      return await _channel.invokeMethod<bool>('installApk', {'url': url}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// فتح الملف اللي خلص في تطبيق المشاهدة أو الموسيقى. بيرجّع false لو
  /// الملف مش موجود في MediaStore.
  Future<bool> openFile(String path, {required bool isAudio}) async {
    try {
      return await _channel.invokeMethod<bool>('openFile', {'path': path, 'isAudio': isAudio}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// مشاركة الملف مع تطبيق تاني.
  Future<bool> shareFile(String path, {required bool isAudio}) async {
    try {
      return await _channel.invokeMethod<bool>('shareFile', {'path': path, 'isAudio': isAudio}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<String?> engineVersion() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('engineVersion');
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
  Future<bool> openFolder({required bool isAudio}) async {
    if (_demo) return true;
    try {
      return await _channel.invokeMethod<bool>('openFolder', {'isAudio': isAudio}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// المساحة الفاضية والكلية. بترجّع `unknown` لو القناة مش موصولة أو
  /// القراءة فشلت، والواجهة بتقول «غير معروف» بدل ما تعرض أرقام غلط.
  Future<StorageSpace> storage() async {
    if (_demo) return const StorageSpace(freeBytes: 12 * 1024 * 1024 * 1024, totalBytes: 64 * 1024 * 1024 * 1024);
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('storage');
      if (raw == null || raw['ok'] != true) return StorageSpace.unknown;
      final free = raw['free'];
      final total = raw['total'];
      if (free is! num || total is! num || total <= 0) return StorageSpace.unknown;
      return StorageSpace(freeBytes: free.toInt(), totalBytes: total.toInt());
    } catch (_) {
      return StorageSpace.unknown;
    }
  }

  /// مكان الحفظ الحقيقي للفيديو والصوت، عشان الواجهة تقول المكان الصح.
  Future<SaveFolders> saveFolders() async {
    if (_demo) return SaveFolders.fallback;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('saveFolders');
      final video = raw?['video'];
      final audio = raw?['audio'];
      if (video is String && audio is String && video.isNotEmpty && audio.isNotEmpty) {
        return SaveFolders(video: video, audio: audio);
      }
      return SaveFolders.fallback;
    } catch (_) {
      return SaveFolders.fallback;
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
        ),
      );
    }
    return MediaInfo(
      title: raw['title'] as String? ?? 'بدون عنوان',
      uploader: raw['uploader'] as String? ?? '',
      source: raw['source'] as String? ?? '',
      durationSeconds: (raw['durationSeconds'] as num?)?.toInt() ?? 0,
      thumbnailUrl: raw['thumbnailUrl'] as String?,
      formats: formats,
    );
  }

  /// بيانات عرض ثابتة، بتظهر بس لما المحرك مش موصول.
  MediaInfo demoMedia(String url) {
    final source = Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? 'archive.org';
    return MediaInfo(
      title: 'Big Buck Bunny — فيلم قصير',
      uploader: source,
      source: source,
      durationSeconds: 596,
      isDemo: true,
      formats: const [
        FormatOption(id: 'mp3-320', label: 'MP3 320', sub: '22.8 م.ب', kind: FormatKind.audio, sizeBytes: 23907532, audioFormat: 'mp3', audioQuality: '320'),
        FormatOption(id: 'mp3-192', label: 'MP3 192', sub: '13.7 م.ب', kind: FormatKind.audio, sizeBytes: 14365158, audioFormat: 'mp3', audioQuality: '192'),
        FormatOption(id: 'mp3-128', label: 'MP3 128', sub: '9.1 م.ب', kind: FormatKind.audio, sizeBytes: 9541888, audioFormat: 'mp3', audioQuality: '128'),
        FormatOption(id: 'm4a', label: 'M4A', sub: 'بدون تحويل', kind: FormatKind.audio, audioFormat: 'm4a', audioQuality: '0'),
        FormatOption(id: '1080', label: '1080p', sub: '59.0 م.ب', kind: FormatKind.video, sizeBytes: 61878609, height: 1080),
        FormatOption(id: '720', label: '720p', sub: '32.4 م.ب', kind: FormatKind.video, sizeBytes: 33973862, height: 720),
        FormatOption(id: '480', label: '480p', sub: '18.2 م.ب', kind: FormatKind.video, sizeBytes: 19084083, height: 480),
        FormatOption(id: '360', label: '360p', sub: '9.4 م.ب', kind: FormatKind.video, sizeBytes: 9856614, height: 360),
        FormatOption(id: '240', label: '240p', sub: '4.1 م.ب', kind: FormatKind.video, sizeBytes: 4299162, height: 240),
        FormatOption(id: '144', label: '144p', sub: '2.3 م.ب', kind: FormatKind.video, sizeBytes: 2411725, height: 144),
      ],
    );
  }
}
