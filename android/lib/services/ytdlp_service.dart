import 'package:flutter/services.dart';

import '../models/models.dart';

/// نتيجة فحص المحرك عند بدء التطبيق.
class EngineStatus {
  const EngineStatus({required this.ok, this.error});

  final bool ok;
  final String? error;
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

  Future<MediaInfo> probe(String url) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('probe', {'url': url});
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
  }) async {
    if (_demo) return 'demo-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final jobId = await _channel.invokeMethod<String>('download', {
        'url': url,
        'mode': option.kind == FormatKind.audio ? 'audio' : 'video',
        'height': option.height,
        'formatId': option.formatId,
        'audioFormat': option.audioFormat,
        'audioQuality': option.audioQuality,
        'folder': folder,
      });
      return jobId ?? 'job-unknown';
    } on MissingPluginException {
      _demo = true;
      return 'demo-${DateTime.now().millisecondsSinceEpoch}';
    } on PlatformException catch (error) {
      throw YtdlpUnavailable(error.message ?? 'تعذّر بدء التنزيل.');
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
