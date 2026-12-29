import 'dart:async';

import '../models/models.dart';
import 'innertube.dart';
import 'subtitles.dart';

/// فحص واحد بمسارين شغّالين في نفس الوقت: المحرك (الجودات) وInnerTube
/// (العنوان والصورة والترجمات).
///
/// القاعدة اللي بتحمي الترتيب:
/// - المحرك هو مصدر الجودات الوحيد. InnerTube مابيضيفش جودات ولا بيمسحها.
/// - بيانات InnerTube بتتطبق لما توصل، حتى لو المحرك خلص قبلها، وبس على
///   نتيجة لسه شغّالة (مش رابط اتغيّر).
/// - فشل InnerTube مايوقفش المحرك.
class ProbeSession {
  ProbeSession({
    required this.url,
    required this.videoId,
    required this.engine,
    required this.fast,
    required this.onUpdate,
    this.isCurrent,
  });

  final String url;
  final String? videoId;
  final Future<MediaInfo> Function(String url) engine;
  final Future<InnerTubePlayer?> Function(String videoId) fast;
  final void Function(MediaInfo media) onUpdate;

  /// الفحص لسه بتاع الرابط الحالي؟ (الشاشة بتقرر ده)
  final bool Function()? isCurrent;

  MediaInfo? _current;
  List<SubtitleTrack> _engineTracks = const <SubtitleTrack>[];
  bool _engineChecked = false;

  /// آخر حالة اتنشرت.
  MediaInfo? get current => _current;

  bool _alive() => isCurrent?.call() ?? true;

  /// بيبدأ المحرك فورًا، وبيستنى نتيجته. InnerTube بيشتغل في نفس الوقت.
  Future<MediaInfo?> run() async {
    final engineFuture = engine(url);
    final fastFuture = videoId == null ? Future<InnerTubePlayer?>.value(null) : fast(videoId!);
    // مفيش انتظار: لما InnerTube يرد، بياناته بتتطبق لو النتيجة لسه حالية.
    unawaited(fastFuture.then(_applyFast).catchError((Object _) {}));

    final MediaInfo probed;
    try {
      probed = await engineFuture;
    } catch (_) {
      rethrow;
    }
    _engineTracks = probed.subtitles;
    _engineChecked = probed.captionsChecked;
    final merged = _mergeWithFast(probed);
    _current = merged;
    if (_alive()) onUpdate(merged);
    return merged;
  }

  void _applyFast(InnerTubePlayer? player) {
    if (player == null || !_alive()) return;
    final base = _current;
    if (base == null) {
      // المحرك لسه ماردّش: بننشر بيانات InnerTube بهيكل من غير جودات.
      final draft = MediaInfo(
        title: player.title,
        uploader: player.channel,
        source: 'youtube',
        durationSeconds: player.durationSeconds,
        thumbnailUrl: player.thumbnailUrl,
        // قايمة الجودات من نفس رد InnerTube: الشيت بيتملي في ثانية بدل ما
        // يفضل بصفر جودات لحد ما المحرك يرد (ولو المحرك فشل، مايفضلش فاضي).
        formats: player.fastFormats,
        subtitles: player.subtitles,
        captionsChecked: player.subtitles.isNotEmpty,
      );
      _current = draft;
      onUpdate(draft);
      return;
    }
    // المحرك خلص: بنضيف بس اللي InnerTube بيجيب — الترجمات، والعنوان لو
    // المحرك مارجّعش عنوان. الجودات زي ما هي بالظبط.
    final merged = MediaInfo(
      title: base.title.isNotEmpty ? base.title : player.title,
      uploader: base.uploader.isNotEmpty ? base.uploader : player.channel,
      source: base.source.isNotEmpty ? base.source : 'youtube',
      durationSeconds: base.durationSeconds > 0 ? base.durationSeconds : player.durationSeconds,
      thumbnailUrl: (base.thumbnailUrl ?? '').isNotEmpty ? base.thumbnailUrl : player.thumbnailUrl,
      formats: base.formats,
      isDemo: base.isDemo,
      limited: base.limited,
      subtitles: mergeSubtitleSources(
        base.subtitles.isNotEmpty ? base.subtitles : _engineTracks,
        player.subtitles,
      ),
      captionsChecked: base.captionsChecked || player.subtitles.isNotEmpty || _engineChecked,
    );
    _current = merged;
    onUpdate(merged);
  }

  MediaInfo _mergeWithFast(MediaInfo probed) {
    // لو InnerTube رد قبل المحرك، ترجماته محفوظة في _current.
    final fastTracks = _current?.subtitles ?? const <SubtitleTrack>[];
    final sameResult = _current != null && _current!.formats.isEmpty;
    return MediaInfo(
      title: probed.title.isNotEmpty ? probed.title : (_current?.title ?? ''),
      uploader: probed.uploader.isNotEmpty ? probed.uploader : (_current?.uploader ?? ''),
      source: probed.source.isNotEmpty ? probed.source : 'youtube',
      durationSeconds: probed.durationSeconds,
      thumbnailUrl: (probed.thumbnailUrl ?? '').isNotEmpty
          ? probed.thumbnailUrl
          : _current?.thumbnailUrl,
      // المحرك هو المصدر لما يرجّع جودات؛ لو رجع فاضي (زي ما بيحصل لما
      // يرفض) بنسيب صفوف InnerTube بدل ما نمسح القايمة قدام المستخدم.
      formats: probed.formats.isEmpty ? (_current?.formats ?? const <FormatOption>[]) : probed.formats,
      isDemo: probed.isDemo,
      limited: probed.limited,
      subtitles: mergeSubtitleSources(
        probed.subtitles.isNotEmpty ? probed.subtitles : _engineTracks,
        sameResult ? fastTracks : const <SubtitleTrack>[],
      ),
      captionsChecked: probed.captionsChecked || _engineChecked || fastTracks.isNotEmpty,
    );
  }
}

/// بوابة نداء واحد لكل مفتاح: نفس الفيديو مرتين = فحص واحد.
class ProbeGate {
  final Map<String, Future<MediaInfo?>> _inflight = <String, Future<MediaInfo?>>{};

  int get size => _inflight.length;

  bool isRunning(String key) => _inflight.containsKey(key);

  Future<MediaInfo?> run(String key, Future<MediaInfo?> Function() task) {
    final running = _inflight[key];
    if (running != null) return running;
    final future = task();
    _inflight[key] = future;
    return future.whenComplete(() {
      _inflight.remove(key);
    });
  }
}
