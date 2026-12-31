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
    this.native,
    required this.onUpdate,
    this.isCurrent,
  });

  final String url;
  final String? videoId;
  final Future<MediaInfo> Function(String url) engine;

  /// قراءة يوتيوب بالجافا (NewPipeExtractor). بتشتغل في نفس وقت الباقي، وأول
  /// ما ترجّع صفوف بتتنشر على الشاشة فورًا — مش بتستنى المحرك ولا InnerTube.
  final Future<MediaInfo?> Function(String url)? native;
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

  /// قياسات الفحص: زمن InnerTube، وهل المحرك اشتغل أصلًا.
  int fastMs = -1;
  DateTime _startedAt = DateTime.now();
  bool engineStarted = false;

  /// InnerTube الأول، والمحرك بس لو InnerTube مقصر.
  ///
  /// قبل كده المحرك كان بيبدأ فورًا مع InnerTube، فـyt-dlp وQuickJS يفضلوا
  /// شغّالين ٣٧-٢٥٦ ثانية لحد المهلة على نفس الجهاز، والواجهة والمشغّل
  /// بيتلخبطوا. دلوقتي: لو رد InnerTube جه بصفوف ليها روابط، مفيش محرك.
  Future<MediaInfo?> run() async {
    _startedAt = DateTime.now();
    final fastFuture = videoId == null
        ? Future<InnerTubePlayer?>.value(null)
        : fast(videoId!);
    final nativeFuture = native?.call(url);
    if (nativeFuture != null) {
      // الجافا بتقرأ الصفحة بنفسها: أول نتيجة بصفوف بتتنشر على طول، والباقي
      // بيكمّل في الخلفية ويضيف اللي عنده.
      unawaited(nativeFuture.then(_applyNative).catchError((Object _) {}));
    }
    // بنستنى InnerTube شوية قصيرة: لو جه بجودات فيها روابط، المحرك مالوش
    // لازمة أصلًا. الوقت ده أرخص بكتير من تشغيل yt-dlp على الفاضي.
    if (videoId != null) {
      InnerTubePlayer? fastPlayer;
      try {
        fastPlayer = await fastFuture.timeout(const Duration(milliseconds: 2500));
      } catch (_) {
        // فشل أو مهلة: المحرك هو اللي بيحدد النتيجة، وInnerTube بيكمّل
        // في الخلفية لو لسه بيرد.
        fastPlayer = null;
        unawaited(fastFuture.then(_applyFast).catchError((Object _) {}));
      }
      if (fastPlayer != null) {
        fastMs = DateTime.now().difference(_startedAt).inMilliseconds;
        _applyFast(fastPlayer);
        final rows = fastPlayer.fastFormats.where(
          (row) => (row.playUrl ?? '').isNotEmpty,
        );
        if (rows.isNotEmpty) {
          final current = _current;
          if (current != null) return current;
        }
      }
    }

    engineStarted = true;
    final engineFuture = engine(url);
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

  /// صفوف الجافا: بتتنشر أول ما توصل لو الشاشة لسه من غير صفوف.
  ///
  /// القاعدة: الصفوف اللي على الشاشة ماتتمسحش. لو InnerTube سبق بصفوف،
  /// الجافا بتضيف بس اللي ناقص (الترجمات والعنوان)، مش بتستبدل القايمة.
  void _applyNative(MediaInfo? media) {
    if (media == null || !_alive()) return;
    final base = _current;
    if (base == null || base.formats.isEmpty) {
      _current = media;
      onUpdate(media);
      return;
    }
    // دمج مش استبدال: بنضيف اللي الجافا عندها ومش موجود عندنا، وبنسيب
    // صفوف InnerTube زي ما هي. قبل كده القايمة كانت بتتستبدل، فـ٢٠ صف
    // بقوا ١٠ لمجرد إن الجافا ردّت بعدنا.
    final mergedFormats = <FormatOption>[...base.formats];
    final seenLabels = <String>{for (final row in mergedFormats) row.label};
    for (final row in media.formats) {
      if (seenLabels.add(row.label)) mergedFormats.add(row);
    }
    if (mergedFormats.length == base.formats.length) return;
    final merged = MediaInfo(
      title: base.title.isNotEmpty ? base.title : media.title,
      uploader: base.uploader.isNotEmpty ? base.uploader : media.uploader,
      source: base.source.isNotEmpty ? base.source : media.source,
      durationSeconds: base.durationSeconds > 0
          ? base.durationSeconds
          : media.durationSeconds,
      thumbnailUrl: (base.thumbnailUrl ?? '').isNotEmpty
          ? base.thumbnailUrl
          : media.thumbnailUrl,
      formats: mergedFormats,
      isDemo: base.isDemo,
      limited: media.limited,
      subtitles: mergeSubtitleSources(base.subtitles, media.subtitles),
      // الجافا مابتقراش الترجمات، فماينفعش تقول إنها «اتأكدت» إن مفيش ترجمة.
      captionsChecked: base.captionsChecked,
      // أصل الاستخراج بيتنقل مع الدمج: ضياعه كان بيخلّي مسار نتيجة البحث
      // يقول clients=unknown ويستخدم UA غلط على المانيفست.
      clientSet: media.clientSet.isNotEmpty ? media.clientSet : base.clientSet,
      clientTier: media.clientTier.isNotEmpty ? media.clientTier : base.clientTier,
    );
    _current = merged;
    onUpdate(merged);
  }

  /// للاختبارات بس: بتطبّق نتيجة InnerTube كأنها وصلت.
  void applyFastForTest(MediaInfo media) {
    _current = media;
    onUpdate(media);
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
        // «مفيش ترجمة» بتتقال بس لما الرد فيه قايمة ترجمات حقيقية (فاضية
        // أو مليانة). رد سليم من غير مفتاح ترجمات مش إجابة، وساعتها الشيت
        // بيفضل يقول «بندوّر على ترجمة…» بدل ما يقلّه مفيش.
        captionsChecked: player.captionsKnown,
        // العميل اللي رد من InnerTube (ANDROID / ANDROID_VR): ده اللي
        // بيحدد UA المانيفست، وكان بيضيع هنا.
        clientSet: player.streamClient.isNotEmpty ? player.streamClient : player.client,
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
      durationSeconds: base.durationSeconds > 0
          ? base.durationSeconds
          : player.durationSeconds,
      thumbnailUrl: (base.thumbnailUrl ?? '').isNotEmpty
          ? base.thumbnailUrl
          : player.thumbnailUrl,
      formats: base.formats,
      isDemo: base.isDemo,
      limited: base.limited,
      subtitles: mergeSubtitleSources(
        base.subtitles.isNotEmpty ? base.subtitles : _engineTracks,
        player.subtitles,
      ),
      // نفس القاعدة: المحرك اللي قالها، أو قايمة InnerTube الحقيقية.
      captionsChecked: base.captionsChecked || player.captionsKnown,
    );
    _current = merged;
    onUpdate(merged);
  }

  MediaInfo _mergeWithFast(MediaInfo probed) {
    // لو InnerTube رد قبل المحرك، ترجماته محفوظة في _current.
    final fastTracks = _current?.subtitles ?? const <SubtitleTrack>[];
    return MediaInfo(
      title: probed.title.isNotEmpty ? probed.title : (_current?.title ?? ''),
      uploader: probed.uploader.isNotEmpty
          ? probed.uploader
          : (_current?.uploader ?? ''),
      source: probed.source.isNotEmpty ? probed.source : 'youtube',
      durationSeconds: probed.durationSeconds,
      thumbnailUrl: (probed.thumbnailUrl ?? '').isNotEmpty
          ? probed.thumbnailUrl
          : _current?.thumbnailUrl,
      // المحرك هو المصدر لما يرجّع جودات؛ لو رجع فاضي (زي ما بيحصل لما
      // يرفض) بنسيب صفوف InnerTube بدل ما نمسح القايمة قدام المستخدم.
      formats: probed.formats.isEmpty
          ? (_current?.formats ?? const <FormatOption>[])
          : probed.formats,
      isDemo: probed.isDemo,
      limited: probed.limited,
      // ترجمات اللي سبق (InnerTube أو الجافا) مابتتمسحش لو المحرك رجع فاضي:
      // ده اللي كان بيخلّي القايمة تختفي بعد ما تكون ظهرت.
      subtitles: mergeSubtitleSources(
        probed.subtitles.isNotEmpty ? probed.subtitles : _engineTracks,
        fastTracks,
      ),
      captionsChecked:
          probed.captionsChecked || _engineChecked || fastTracks.isNotEmpty,
    );
  }
}

/// بوابة نداء واحد لكل مفتاح: نفس الفيديو مرتين = فحص واحد.
class ProbeGate {
  final Map<String, Future<MediaInfo?>> _inflight =
      <String, Future<MediaInfo?>>{};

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
