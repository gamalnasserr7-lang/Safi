enum FormatKind { audio, video }

class FormatOption {
  const FormatOption({
    required this.id,
    required this.label,
    required this.sub,
    required this.kind,
    this.sizeBytes,
    this.height,
    this.formatId,
    this.audioFormat,
    this.audioQuality,
  });

  final String id;
  final String label;
  final String sub;
  final FormatKind kind;
  final int? sizeBytes;
  final int? height;
  final String? formatId;
  final String? audioFormat;
  final String? audioQuality;
}

class MediaInfo {
  const MediaInfo({
    required this.title,
    required this.uploader,
    required this.source,
    required this.durationSeconds,
    this.thumbnailUrl,
    this.formats = const [],
    this.isDemo = false,
  });

  final String title;
  final String uploader;
  final String source;
  final int durationSeconds;
  final String? thumbnailUrl;
  final List<FormatOption> formats;
  final bool isDemo;
}

/// حالة التنزيل. `queued` و`paused` اتضافوا مع الطابور، والقراءة من السجل
/// القديم بتشتغل عادي لأن الأسماء القديمة لسه موجودة زي ما هي.
enum DownloadPhase { queued, running, paused, done, failed, cancelled }

class DownloadItem {
  DownloadItem({
    required this.id,
    required this.title,
    required this.label,
    required this.phase,
    this.percent = 0,
    this.speedBytesPerSecond,
    this.etaSeconds,
    this.message,
    this.isDemo = false,
    this.url,
    this.formatId,
    this.height,
    this.kind,
    this.audioFormat,
    this.audioQuality,
    this.savedPath,
    this.isAudio = false,
    this.expectedBytes,
    this.stagingKey,
    this.extras = const <DownloadOption>[],
  });

  String id;
  final String title;
  final String label;
  DownloadPhase phase;
  double percent;
  double? speedBytesPerSecond;
  int? etaSeconds;
  String? message;
  final bool isDemo;

  /// بيانات كافية لإعادة المحاولة بعد ما التطبيق يتقفل ويتفتح.
  final String? url;
  final String? formatId;
  final int? height;
  final FormatKind? kind;
  final String? audioFormat;
  final String? audioQuality;

  /// مكان الملف بعد ما اتحفظ، لو التنزيل خلص.
  String? savedPath;
  bool isAudio;

  /// الحجم المتوقع وقت الاختيار. بيتحفظ عشان فحص المساحة يشتغل للعنصر
  /// اللي بيبدأ من الطابور أو بعد ما التطبيق يتقفل ويتفتح.
  int? expectedBytes;

  /// خيارات إضافية بتتنفّذ مع التنزيل: ترجمة، أو جزء محدد من الفيديو.
  final List<DownloadOption> extras;

  /// اسم مجلد التنزيل المؤقت بتاع العنصر.
  ///
  /// بيتحفظ عشان التكميل بعد الإيقاف المؤقت (أو بعد إعادة تشغيل التطبيق)
  /// يستخدم نفس المجلد، وyt-dlp يكمّل من المكان اللي وقف فيه.
  String? stagingKey;

  bool get isActive => phase == DownloadPhase.running;

  /// في الطابور ومستني دوره.
  bool get isQueued => phase == DownloadPhase.queued;

  /// اتوقف مؤقتًا وبيستكمل من نفس النقطة.
  bool get isPaused => phase == DownloadPhase.paused;

  /// لسه في الطابور أو شغال أو متوقف: الحالات اللي بتتحسب في الطابور.
  bool get isLive =>
      phase == DownloadPhase.running ||
      phase == DownloadPhase.queued ||
      phase == DownloadPhase.paused;

  /// حفظ العنصر في السجل المحلي. كل الحقول اللي بتتحفظ بسيطة (نصوص وأرقام)
  /// عشان الملف يفضل مقروء لو اتفتح بإيد.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'label': label,
        'phase': phase.name,
        'percent': percent,
        'message': message,
        'isDemo': isDemo,
        'url': url,
        'formatId': formatId,
        'height': height,
        'kind': kind?.name,
        'audioFormat': audioFormat,
        'audioQuality': audioQuality,
        'savedPath': savedPath,
        'isAudio': isAudio,
        'expectedBytes': expectedBytes,
        'stagingKey': stagingKey,
        'extras': extras.map((option) => option.toJson()).toList(),
      };

  /// قراءة متسامحة: أي حقل ناقص أو نوعه غلط بياخد قيمة افتراضية بدل ما
  /// القراءة كلها تفشل.
  factory DownloadItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawPercent = json['percent'];
    final rawPhase = json['phase'];
    final percent = rawPercent is num ? rawPercent.toDouble() : 0.0;
    final phaseName = rawPhase is String ? rawPhase : '';
    return DownloadItem(
      id: rawId is String && rawId.trim().isNotEmpty
          ? rawId
          : 'saved-${DateTime.now().microsecondsSinceEpoch}',
      title: _text(json['title'], 'بدون عنوان'),
      label: _text(json['label'], ''),
      phase: DownloadPhase.values.firstWhere(
        (value) => value.name == phaseName,
        orElse: () => DownloadPhase.cancelled,
      ),
      percent: percent.isFinite ? percent.clamp(0, 100).toDouble() : 0,
      message: json['message'] is String ? json['message'] as String : null,
      isDemo: json['isDemo'] == true,
      url: json['url'] is String ? json['url'] as String : null,
      formatId: json['formatId'] is String ? json['formatId'] as String : null,
      height: json['height'] is num ? (json['height'] as num).toInt() : null,
      kind: FormatKind.values.firstWhere(
        (value) => value.name == json['kind'],
        orElse: () => FormatKind.video,
      ),
      audioFormat: json['audioFormat'] is String ? json['audioFormat'] as String : null,
      audioQuality: json['audioQuality'] is String ? json['audioQuality'] as String : null,
      savedPath: json['savedPath'] is String ? json['savedPath'] as String : null,
      isAudio: json['isAudio'] == true,
      expectedBytes: json['expectedBytes'] is num ? (json['expectedBytes'] as num).toInt() : null,
      stagingKey: json['stagingKey'] is String ? json['stagingKey'] as String : null,
      extras: json['extras'] is List
          ? (json['extras'] as List)
              .map(DownloadOption.fromJson)
              .whereType<DownloadOption>()
              .toList()
          : const <DownloadOption>[],
    );
  }

  static String _text(Object? value, String fallback) =>
      value is String && value.trim().isNotEmpty ? value : fallback;
}

/// نتيجة بحث واحدة.
class SearchResult {
  const SearchResult({
    required this.id,
    required this.title,
    required this.url,
    required this.thumbnailUrl,
    this.durationSeconds,
    this.uploader = '',
  });

  final String id;
  final String title;
  final String url;
  final String thumbnailUrl;
  final int? durationSeconds;
  final String uploader;

  factory SearchResult.fromMap(Map<String, dynamic> map) {
    final id = (map['id'] as String?) ?? '';
    return SearchResult(
      id: id,
      title: (map['title'] as String?)?.trim().isNotEmpty == true
          ? map['title'] as String
          : 'بدون عنوان',
      url: (map['url'] as String?)?.trim().isNotEmpty == true
          ? map['url'] as String
          : 'https://www.youtube.com/watch?v=$id',
      thumbnailUrl: (map['thumbnail'] as String?)?.trim().isNotEmpty == true
          ? map['thumbnail'] as String
          : 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
      durationSeconds: (map['duration'] as num?)?.toInt(),
      uploader: (map['uploader'] as String?) ?? '',
    );
  }
}

/// خيار إضافي بيتنفّذ على التنزيل: مفتاح للمحرك وقيمة اختيارية.
///
/// الشكل ده عشان يتخزن مع العنصر ويتطبق تاني في التكميل وإعادة المحاولة،
/// وكمان عشان الفلاجز تتولد في دالة نقية تتختبر.
class DownloadOption {
  const DownloadOption(this.key, [this.value]);

  final String key;
  final String? value;

  Map<String, dynamic> toJson() => <String, dynamic>{'key': key, 'value': value};

  /// قراءة متسامحة: أي عنصر مش مفهوم بيترجع null ويتم تجاهله.
  static DownloadOption? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key'];
    if (key is! String || key.trim().isEmpty) return null;
    final value = raw['value'];
    return DownloadOption(key, value is String ? value : null);
  }

  @override
  bool operator ==(Object other) =>
      other is DownloadOption && other.key == key && other.value == value;

  @override
  int get hashCode => Object.hash(key, value);

  @override
  String toString() => value == null ? key : '$key $value';
}

/// عنصر واحد في playlist أو قناة.
class PlaylistItem {
  const PlaylistItem({
    required this.id,
    required this.title,
    required this.url,
    this.durationSeconds,
    this.thumbnailUrl = '',
  });

  final String id;
  final String title;
  final String url;
  final int? durationSeconds;
  final String thumbnailUrl;

  factory PlaylistItem.fromMap(Map<String, dynamic> map) {
    final id = (map['id'] as String?) ?? '';
    final url = (map['url'] as String?)?.trim() ?? '';
    return PlaylistItem(
      id: id,
      title: (map['title'] as String?)?.trim().isNotEmpty == true
          ? map['title'] as String
          : 'بدون عنوان',
      url: url.isNotEmpty ? url : 'https://www.youtube.com/watch?v=$id',
      durationSeconds: (map['duration'] as num?)?.toInt(),
      thumbnailUrl: (map['thumbnail'] as String?) ?? '',
    );
  }
}

/// قائمة عناصر جاية من رابط playlist أو قناة.
class PlaylistInfo {
  const PlaylistInfo({required this.title, required this.items});

  final String title;
  final List<PlaylistItem> items;

  int get totalSeconds => items.fold(0, (sum, item) => sum + (item.durationSeconds ?? 0));
}

/// إعدادات التطبيق، محفوظة على الجهاز.
class AppSettings {
  const AppSettings({
    this.folder = 'Download/Safi',
    this.defaultQuality = '1080p',
    this.wifiOnly = true,
    this.blockSites = true,
    this.islamicBackground = true,
    this.clipboardDetection = false,
    this.concurrency = 1,
  });

  final String folder;
  final String defaultQuality;
  final bool wifiOnly;
  final bool blockSites;
  final bool islamicBackground;
  final bool clipboardDetection;

  /// عدد التنزيلات في نفس الوقت (١ إلى ٥).
  final int concurrency;

  AppSettings copyWith({
    String? folder,
    String? defaultQuality,
    bool? wifiOnly,
    bool? blockSites,
    bool? islamicBackground,
    bool? clipboardDetection,
    int? concurrency,
  }) {
    return AppSettings(
      folder: folder ?? this.folder,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      blockSites: blockSites ?? this.blockSites,
      islamicBackground: islamicBackground ?? this.islamicBackground,
      clipboardDetection: clipboardDetection ?? this.clipboardDetection,
      concurrency: concurrency ?? this.concurrency,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'folder': folder,
        'defaultQuality': defaultQuality,
        'wifiOnly': wifiOnly,
        'blockSites': blockSites,
        'islamicBackground': islamicBackground,
        'clipboardDetection': clipboardDetection,
        'concurrency': concurrency,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const defaults = AppSettings();
    final folder = json['folder'];
    final quality = json['defaultQuality'];
    return AppSettings(
      folder: folder is String && folder.trim().isNotEmpty ? folder : defaults.folder,
      defaultQuality:
          quality is String && quality.trim().isNotEmpty ? quality : defaults.defaultQuality,
      wifiOnly: json['wifiOnly'] is bool ? json['wifiOnly'] as bool : defaults.wifiOnly,
      blockSites: json['blockSites'] is bool ? json['blockSites'] as bool : defaults.blockSites,
      islamicBackground:
          json['islamicBackground'] is bool ? json['islamicBackground'] as bool : defaults.islamicBackground,
      clipboardDetection: json['clipboardDetection'] is bool
          ? json['clipboardDetection'] as bool
          : defaults.clipboardDetection,
      concurrency: json['concurrency'] is num
          ? (json['concurrency'] as num).toInt().clamp(1, 5)
          : defaults.concurrency,
    );
  }
}
