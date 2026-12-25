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

enum DownloadPhase { running, done, failed, cancelled }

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

  bool get isActive => phase == DownloadPhase.running;
}
