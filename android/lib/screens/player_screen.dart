import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../services/play_trace.dart';
import '../services/stream_probe.dart';
import '../services/reconnect.dart';
import '../services/stream_policy.dart';
import '../services/subtitles.dart';
import '../services/url_validator.dart';
import '../theme/app_theme.dart';
import '../widgets/busy_pulse.dart';
import '../widgets/waiting_ring.dart';

/// مشاهدة قبل التنزيل: بيشغّل الستريم المباشر اللي جواه صوت، وبيرسم الترجمة
/// اللي المستخدم اختارها فوق الفيديو.
///
/// الترجمة بتيجي من نفس استخراج الجودات (مفيش أي نداء تاني للمحرك)، فلو
/// الفيديو مالوش ترجمة بنقولها بصراحة بدل ما نعرض قايمة فاضية.
/// هوية المتصفح اللي بنطلب بيها ملف الترجمة. يوتيوب بيربط الملف بالعميل
/// اللي جاب رابطه، وطلب بـUser-Agent بتاع Dart بيرجع ٢٠٠ فاضي.
const String timedTextUserAgent =
    'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

/// اللي المشغّل بيلاقيه لما حل الرابط يخلص: ستريم مباشر أو ملف محلي،
/// ومعاهم الترجمات اللي الفحص جابها.
class PlayTarget {
  const PlayTarget(
    this.url, {
    this.isLocal = false,
    this.subtitles = const <SubtitleTrack>[],
    this.quality,
    this.clientSet = '',
    this.codec = '',
    this.httpHeaders = const <String, String>{},
    this.isDash = false,
  });

  final String url;
  final bool isLocal;
  final List<SubtitleTrack> subtitles;
  final String? quality;

  /// كوديك الفيديو: avc1 / vp9 / av01. بيتسجل في الأثر عشان سطر واحد يقول
  /// لو الفشل بسبب كوديك مش مدعوم.
  final String codec;

  /// مجموعة عملاء يوتيوب اللي جابت الرابط ده. web أقل ثقة (بيطلب منه
  /// يوتيوب PO Token)، فبيتعامل كبديل في الاسترداد.
  final String clientSet;

  /// هيدرات لازم تروح مع كل طلب على الرابط (تيك توك بيرد 403 من غيرها).
  final Map<String, String> httpHeaders;

  /// الرابط مانيفست DASH محلي: المشغّل لازم يعرف إنه DASH مش ملف.
  final bool isDash;
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.title,
    this.url = '',
    this.quality,
    this.subtitles = const <SubtitleTrack>[],
    this.isLocal = false,
    this.visitorData,
    this.resolveTarget,
    this.onOrphanTarget,
    this.httpHeaders = const <String, String>{},
    this.isDash = false,
    this.onCancelResolve,
    this.onRefreshStream,
    this.thumbnailUrl,
    this.isYouTube = true,
  });

  final String title;
  final String url;
  final String? quality;
  final List<SubtitleTrack> subtitles;

  /// المشغّل بيفتح قبل ما الرابط يبقى جاهز: الشاشة بتظهر بالعنوان والصورة
  /// وحلقة انتظار، والدالة دي بترجّع اللي يتشغّل.
  final Future<PlayTarget?> Function()? resolveTarget;

  /// الهدف وصل بعد ما الشاشة اتقفلت: الملف متسابش، بيتسلّم لمين يفتحه.
  final void Function(PlayTarget target)? onOrphanTarget;

  /// هيدرات التشغيل من المصدر السريع (فيسبوك/تيك توك).
  final Map<String, String> httpHeaders;

  /// الرابط مانيفست DASH محلي: المشغّل يفتحه كـDASH مش كملف.
  final bool isDash;

  /// المستخدم خرج وهو لسه بيحل الرابط: الفحص الشغّال يتلغي.
  final VoidCallback? onCancelResolve;

  /// صورة الفيديو اللي بتتعرض وهي بتجهّز.
  final String? thumbnailUrl;

  /// بيجيب رابط تشغيل جديد لنفس الفيديو لما الرابط القديم يبقى منتهي.
  /// [preferClients] بيطلب إعادة استخراج بعميل معيّن (مش InnerTube).
  final Future<String?> Function({String? preferClients})? onRefreshStream;

  /// الفيديو من يوتيوب؟ بيحدد جملة فشل الترجمة: يوتيوب ليه جملته،
  /// والمصادر التانية ليها جملة محايدة.
  final bool isYouTube;

  /// الملف محلي على الجهاز (نسخة مشاهدة اتحضّرت) بدل ستريم على النت.
  final bool isLocal;

  /// نفس visitorData بتاع جلسة InnerTube. يوتيوب بيربط رابط الترجمة بيه،
  /// ومن غيره بيرد 200 بجسم فاضي. نفس اللي `_fetchSubtitleCues` بيبعته.
  final String? visitorData;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  String? _error;
  bool _ready = false;
  // المشغّل بيشتغل من الشبكة: لما الاتصال يتقطع بنعرض «بنستنى النت» وبنجرّب
  // من نفس المكان لوحده، من غير ما المستخدم يدوس حاجة.
  bool _buffering = false;
  bool _stalled = false;
  bool _retrying = false;
  bool _firstPositionTick = false;
  PlaybackHandle? _handle;
  late final ReconnectRunner _reconnector;

  /// أصل الرابط الشغّال: منه بنعرف نطلب إعادة استخراج من عميل تاني بعد 403.
  String _playClientSet = '';

  /// آخر فشل اتشاف، بيتسلّم لـ[ReconnectRunner] عشان يعرف يحدّث الرابط ولا
  /// لأ. بيتفضّى بعد كل محاولة.
  PlaybackFailure? _lastFailure;

  /// تشخيص رابط الميديا وقت الفشل (طلب واحد صغير، مش مسار تشغيل).
  final StreamProbe _probe = StreamProbe();

  /// كوديك الرابط اللي بنحاول نشغّله: avc1 / vp9 / av01.
  String _playCodec = '';
  Timer? _ticker;
  SubtitleTrack? _track;
  List<Cue> _cues = const <Cue>[];
  String? _cueText;
  String? _trackError;
  bool _loadingTrack = false;

  /// الرابط اللي اتحل بعد ما الشاشة اتفتحت، وحالة الانتظار بتاعته.
  String? _resolvedUrl;
  bool _resolvedLocal = false;
  bool _resolving = false;
  List<SubtitleTrack> _resolvedSubtitles = const <SubtitleTrack>[];
  String? _resolvedQuality;

  /// هيدرات جاية من الهدف نفسه (المصادر السريعة): بتروح مع طلبات المشغّل.
  Map<String, String> _resolvedHeaders = const <String, String>{};

  /// الهيدرات اللي بتتبعت مع طلبات الشبكة: من الودجت، أو من الهدف اللي وصل
  /// بعد الحل (المصادر السريعة زي تيك توك).
  /// المشغّل بيفتح على مانيفست DASH محلي؟
  bool get _playIsDash =>
      widget.isDash || (_resolvedUrl != null && _resolvedDash);

  bool _resolvedDash = false;

  Map<String, String> get _httpHeaders =>
      widget.httpHeaders.isNotEmpty ? widget.httpHeaders : _resolvedHeaders;

  String get _playUrl => _resolvedUrl ?? widget.url;
  bool get _playIsLocal =>
      _resolvedUrl == null ? widget.isLocal : _resolvedLocal;
  List<SubtitleTrack> get _subtitles =>
      widget.subtitles.isNotEmpty ? widget.subtitles : _resolvedSubtitles;
  String? get _quality => widget.quality ?? _resolvedQuality;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
    WidgetsBinding.instance.addObserver(this);
    _reconnector = ReconnectRunner(
      factory: () => _VideoHandle(
        _playIsLocal
            ? VideoPlayerController.file(File(_playUrl))
            : VideoPlayerController.networkUrl(
            Uri.parse(_playUrl),
            httpHeaders: _httpHeaders,
            formatHint: _playIsDash ? VideoFormat.dash : null,
          ),
      ),
      // رابط جديد لنفس الفيديو، ومشغّل جديد عليه. الرابط الموقّع عمره قصير،
      // وإعادة المحاولة على نفس الرابط الميت مش بتنفع.
      // الرابط الميت: بنطلب عميل تاني لو عرفنا الأصل، وإلا نفس المسار.
      refreshUrl: widget.onRefreshStream == null
          ? null
          : () => widget.onRefreshStream!(
              preferClients: _playClientSet.isEmpty
                  ? null
                  : alternativeClientsFor(_playClientSet),
            ),
      factoryForUrl: (url) =>
          () => _VideoHandle(VideoPlayerController.networkUrl(
          Uri.parse(url),
          httpHeaders: _httpHeaders,
            formatHint: _playIsDash ? VideoFormat.dash : null,
        )),
      current: () => _handle,
      adopt: _adopt,
      isAlive: () => mounted,
    );
    if (widget.url.trim().isEmpty && widget.resolveTarget != null) {
      // بعد أول إطار: الحل بيكتب في حالة التطبيق، والكتابة أثناء البناء
      // بترمي «setState called during build».
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_resolveThenOpen());
      });
    } else {
      _open();
    }
    // ترجمة واحدة على الجهاز جنب الفيديو: بتتفتح لوحدها. المستخدم مش
    // محتاج يدوّر عليها في قايمة عشان يشوف النص اللي نزّله.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _autoPickLocalTrack();
    });
  }

  void _autoPickLocalTrack() {
    if (_track != null) return;
    final local = widget.subtitles.where(
      (track) => track.filePath?.isNotEmpty == true,
    );
    if (local.length != 1) return;
    unawaited(_pickTrack(local.first));
  }

  /// الشاشة بقت مفتوحة خلاص: بنحل الرابط في الخلفية، والمستخدم شايف العنوان
  /// والصورة وحلقة انتظار بدل بلوك مموّه على شاشة تانية.
  Future<void> _resolveThenOpen() async {
    setState(() => _resolving = true);
    PlayTarget? target;
    try {
      target = await widget.resolveTarget!();
    } catch (error) {
      // ignore: avoid_print
      print('DBG resolve threw $error');
      target = null;
    }
    if (!mounted) {
      // الشاشة اتقفلت والتجهيز كان لسه شغّال: الملف اتحضّر فعلًا، فبيتبعت
      // لبره بدل ما يضيع.
      final orphan = target;
      if (orphan != null && orphan.isLocal) widget.onOrphanTarget?.call(orphan);
      return;
    }
    setState(() => _resolving = false);
    final resolved = target;
    if (resolved == null || resolved.url.trim().isEmpty) {
      setState(
        () =>
            _error = 'مش عارف أشغّل الفيديو ده دلوقتي. نزّله وشوفه من المكتبة.',
      );
      return;
    }
    PlayTrace.instance.log(
      'PLAYER_TARGET_APPLIED',
      fields: <String, String>{
        'local': resolved.isLocal ? '1' : '0',
        'file': resolved.url.split('/').last,
      },
    );
    setState(() {
      _resolvedUrl = resolved.url;
      _resolvedLocal = resolved.isLocal;
      _resolvedSubtitles = resolved.subtitles;
      _resolvedQuality = resolved.quality;
      _resolvedDash = resolved.isDash;
      _resolvedDash = resolved.isDash;
      _resolvedHeaders = resolved.httpHeaders;
      _playClientSet = resolved.clientSet;
      _playCodec = resolved.codec;
    });
    if (!resolved.isLocal) {
      PlayTrace.instance.log(
        'STREAM_URL_ORIGIN',
        fields: <String, String>{
          'clients': resolved.clientSet.isEmpty
              ? 'unknown'
              : resolved.clientSet,
        },
      );
    }
    await _open();
  }

  Future<void> _open() async {
    // رابط مش صالح مايتسلّمناش للمشغّل أصلًا: رسالة واضحة بدل استثناء
    // من داخل ExoPlayer.
    if (!_playIsLocal && !UrlValidator.isPlayableStream(_playUrl)) {
      setState(
        () =>
            _error = 'مش عارف أشغّل الفيديو ده دلوقتي. نزّله وشوفه من المكتبة.',
      );
      return;
    }
    // مشغّل قديم لسه موجود؟ بيتقفل قبل ما نعمل واحد جديد: مشغّلين على نفس
    // السطح = فشل مضمون.
    await _disposeControllerQuietly(_controller);
    final trace = PlayTrace.instance;
    trace.log(
      'PLAYER_CREATE_BEGIN',
      fields: <String, String>{'local': _playIsLocal ? '1' : '0'},
    );
    final controller = _playIsLocal
        ? VideoPlayerController.file(File(_playUrl))
        : VideoPlayerController.networkUrl(
            Uri.parse(_playUrl),
            httpHeaders: _httpHeaders,
            formatHint: _playIsDash ? VideoFormat.dash : null,
          );
    _controller = controller;
    _handle = _VideoHandle(controller);
    try {
      // مهلة صريحة على التهيئة: مشغّل على رابط ميت كان بيقعد يستنى للأبد
      // من غير أي خطأ ومن غير أي كلمة، والشاشة تفضل على «بنجهّز الفيديو…».
      await controller.initialize().timeout(const Duration(seconds: 15));
      trace.log('PLAYER_READY');
      if (!mounted) return;
      setState(() => _ready = true);
      trace.log('PLAYER_WIDGET_VISIBLE');
      trace.log('SOURCE_SET_BEGIN');
      await controller.play();
      trace.log('SOURCE_SET_END', fields: <String, String>{'ok': '1'});
      controller.addListener(_onPlayerValue);
      _startCueTicker(controller);
    } on TimeoutException {
      // الرابط ماردّش في ١٥ ثانية: بنقفل المشغّل ده قبل أي محاولة تانية
      // (مشغّلين على نفس السطح = فشل مضمون)، وبنقول للمستخدم، وبنحاول
      // استرداد مرة واحدة بس.
      // المهلة لوحدها مابتقولش السبب: بنسأل الرابط نفسه، وبنسجل كل اللي
      // نعرفه (كود ExoPlayer لو وصل، الحالة، النوع، المضيف).
      await _logInitFailure('timeout', controller, null);
      await _disposeControllerQuietly(controller);
      if (!mounted) return;
      _lastFailure = PlaybackFailure.urlExpired;
      setState(() {
        _ready = false;
        _error = 'مش عارف أشغّل الفيديو ده مباشر. نزّله وشوفه من المكتبة.';
      });
      unawaited(_reconnect());
      return;
    } catch (e) {
      if (!mounted) return;
      // رفض رابط الميديا (403/410/توكن) بيتسجل بسطر مميز: مش نفس فشل
      // التجهيز ولا نفس انتهاء الرابط، ولازم يبان لوحده في التقرير.
      final raw = e.toString();
      if (raw.contains('403') ||
          raw.toLowerCase().contains('token') ||
          raw.contains('410')) {
        PlayTrace.instance.log(
          'PLAYBACK_TOKEN_BLOCKED',
          fields: <String, String>{
            'stage': 'first_open',
            'clients': _playClientSet.isEmpty ? 'unknown' : _playClientSet,
          },
        );
      }
      // سبب الفشل بالتفصيل قبل أي تصنيف: كود ExoPlayer، الحالة، النوع.
      await _logInitFailure('error', controller, e);
      _lastFailure = classifyPlaybackError(e);
      // فشل أول تشغيل مش نهاية: بنجرّب تاني بنفس طريقة الاستئناف.
      setState(() {
        _ready = false;
        _error = 'مش عارف أشغّل الفيديو ده مباشر. نزّله وشوفه من المكتبة.';
      });
      unawaited(_reconnect());
      return;
    }
  }

  /// تشخيص فشل التهيئة: سطر واحد فيه كل اللي نعرفه، من غير الرابط.
  ///
  /// `PLAYER_INIT_TIMEOUT` كان بيطلع من غير أي حقل، و`PLAYER_INIT_FAILED`
  /// مكانش موجود خالص: نفس مرض `engine=-` — حالة نهائية من غير سبب.
  Future<void> _logInitFailure(
    String stage,
    VideoPlayerController controller,
    Object? error,
  ) async {
    String message;
    if (error == null) {
      final fromValue = controller.value.errorDescription;
      message = fromValue == null || fromValue.isEmpty
          ? '-'
          : redactText(fromValue);
    } else {
      message = describePlayerError(error);
    }
    final facts = UrlFacts.of(_playUrl);
    StreamProbeResult? probe;
    if (!_playIsLocal) {
      probe = await _probe.run(_playUrl);
    }
    PlayTrace.instance.log(
      stage == 'timeout' ? 'PLAYER_INIT_TIMEOUT' : 'PLAYER_INIT_FAILED',
      fields: <String, String>{
        'stage': stage,
        'local': _playIsLocal ? '1' : '0',
        'clients': _playClientSet.isEmpty ? 'unknown' : _playClientSet,
        // كود ExoPlayer واسمه لو الرسالة فيهم، والحالة اللي الرابط رد بيها.
        'code': exoErrorCode(message) ?? '-',
        'http': '${httpStatusFrom(message) ?? '-'}',
        'host': facts.host,
        'sig': facts.signed ? '1' : '0',
        'range': facts.ranged ? '1' : '0',
        'codec': _playCodec.isEmpty ? '-' : _playCodec,
        'detail': message,
        if (probe != null) ...probe.fields(),
      },
    );
  }

  /// بيتخلص من مشغّل من غير ما يرمي: التخلص نفسه مايفشّلش الشاشة.
  Future<void> _disposeControllerQuietly(
    VideoPlayerController? controller,
  ) async {
    if (controller == null) return;
    try {
      controller.removeListener(_onPlayerValue);
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
    if (identical(_controller, controller)) {
      _controller = null;
      _handle = null;
    }
  }

  void _startCueTicker(VideoPlayerController controller) {
    // ٤ مرات في الثانية: الشريط وزرار التشغيل بيتحدّثوا مع الفيديو، والترجمة
    // بتتغيّر لما يحين وقتها. قبل كده كان بيبني بس لما نص الترجمة يتغيّر،
    // فالمؤشر كان بيقف مكانه في فيديو من غير ترجمة.
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final text = cueAt(_cues, controller.value.position);
      setState(() => _cueText = text);
    });
  }

  /// حالة المشغّل: تخزين (buffering) وخطأ. الاتنين بيتحلّوا لوحدهم.
  void _onPlayerValue() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final value = controller.value;
    if (!value.isInitialized) return;
    final buffering =
        value.isBuffering ||
        (!value.isPlaying && !value.hasError && !value.isCompleted && _ready);
    if (buffering != _buffering) {
      PlayTrace.instance.log(buffering ? 'BUFFERING_BEGIN' : 'BUFFERING_END');
      setState(() => _buffering = buffering);
    }
    // أول «تكّة» في موضع التشغيل. دي مش إطار أول: الموضع بيتحرك حتى لو
    // الصورة لسه ماظهرتش (الصوت بيسبق الصورة). الحدث اسمه بيقول كده.
    //
    // قياس الإطار الأول الحقيقي محتاج `onRenderedFirstFrame` من ExoPlayer،
    // و`video_player_android` 2.13.0 مابيوصّلهاش (المستمع بتاعه فيه
    // onPlaybackStateChanged وonIsPlayingChanged وبس). فالقياس ده مسجّل
    // كـ«أول تكّة موضع»، ومفيش FIRST_FRAME هنا.
    if (!_firstPositionTick &&
        value.isPlaying &&
        value.position > Duration.zero) {
      _firstPositionTick = true;
      PlayTrace.instance.log(
        'FIRST_POSITION_TICK',
        fields: <String, String>{
          'source': 'position_tick',
          'ms_pos': '${value.position.inMilliseconds}',
        },
      );
    }
    if (value.hasError) {
      PlayTrace.instance.log(
        'PLAY_ERROR',
        fields: <String, String>{
          'code': 'player_error',
          'category': 'player',
          'stage': _ready ? 'playing' : 'init',
        },
      );
      _lastFailure = classifyPlaybackError(
        value.errorDescription ?? 'player_error',
      );
      setState(() {
        _buffering = true;
        _stalled = true;
      });
      unawaited(_reconnect());
    }
  }

  /// إعادة اتصال تلقائية: [ReconnectRunner] هو اللي بيدير المحاولات،
  /// بمحاولة واحدة في المرة، وبملكية واضحة للمشغّل.
  Future<void> _reconnect() async {
    if (_playIsLocal) return;
    if (_retrying) return;
    _retrying = true;
    setState(() {
      _buffering = true;
      _stalled = true;
    });
    final reason = _lastFailure;
    _lastFailure = null;
    final recovered = await _reconnector.run(reason: reason);
    _retrying = false;
    if (!mounted) return;
    if (!recovered) {
      setState(() {
        _stalled = false;
        _buffering = false;
        _error =
            'النت قطع والفيديو وقف. جرّب تشغّله تاني، أو نزّله وشوفه من المكتبة.';
      });
    }
  }

  /// المشغّل الجديد بقى هو النشط: الملكية بتتنقل هنا بس.
  void _adopt(PlaybackHandle fresh) {
    final handle = fresh as _VideoHandle;
    _ticker?.cancel();
    setState(() {
      _controller = handle.controller;
      _ready = true;
      _buffering = false;
      _stalled = false;
      _error = null;
      // مصدر جديد: حالة «أول تكّة موضع» بتبدأ من الأول.
      _firstPositionTick = false;
    });
    handle.controller.addListener(_onPlayerValue);
    _startCueTicker(handle.controller);
  }

  Future<void> _pickTrack(SubtitleTrack? track) async {
    setState(() {
      _track = track;
      _cues = const <Cue>[];
      _cueText = null;
      _trackError = null;
    });
    if (track == null) return;
    // ترجمة على الجهاز: بتتقري من الملف نفسه، مفيش شبكة ومفيش رابط.
    final localFile = track.filePath;
    if (localFile != null && localFile.isNotEmpty) {
      setState(() => _loadingTrack = true);
      final cues = await readLocalCues(localFile);
      if (!mounted) return;
      setState(() {
        _loadingTrack = false;
        if (cues == null) {
          _trackError = 'مش قادر أقرا ملف الترجمة اللي جنب الفيديو.';
        } else {
          _cues = cues;
          if (cues.isEmpty) {
            _trackError = 'ملف الترجمة اللي جنب الفيديو مفيهوش سطور.';
          }
        }
      });
      return;
    }
    final url = track.url;
    if (url == null || url.isEmpty) {
      setState(() => _trackError = 'الترجمة دي مش موجودة كملف.');
      return;
    }
    setState(() => _loadingTrack = true);
    // الكلاينت بيتقفل على كل المسارات: نجاح، فشل، أو خروج من الشاشة.
    final client = HttpClient();
    final trace = DiscoveryTrace.instance;
    trace.begin(
      'subtitle',
      videoHash: PlayTrace.hashVideo(widget.url),
      source: 'player_track',
    );
    trace.log(
      'subtitle',
      'SUBTITLE_TRACK_FETCH_BEGIN',
      fields: <String, String>{'lang': track.code, 'has_url': '1'},
    );
    try {
      // بنجرّب الصيغ بالترتيب (json3 → vtt → الرابط زي ما هو): يوتيوب بيرد
      // ٢٠٠ بجسم فاضي لصيغة وبيشتغل على التانية.
      var status = 0;
      var bytes = 0;
      var cues = const <Cue>[];
      for (final candidate in captionFetchUrls(url)) {
        final request = await client.getUrl(Uri.parse(candidate));
        request.headers.set(HttpHeaders.acceptLanguageHeader, 'ar,en;q=0.8');
        // نفس هوية العميل اللي جاب الرابط: timedtext بيرفض يوزر-إيجنت
        // Dart الافتراضي أحيانًا ويرد ٢٠٠ فاضي.
        request.headers.set(HttpHeaders.userAgentHeader, timedTextUserAgent);
        final visitor = widget.visitorData;
        if (visitor != null && visitor.isNotEmpty) {
          request.headers.set('X-Goog-Visitor-Id', visitor);
        }
        final response = await request.close();
        final text = await response.transform(utf8.decoder).join();
        status = response.statusCode;
        bytes = text.length;
        cues = parseCues(text);
        if (status == 200 && cues.isNotEmpty) break;
      }
      trace.log(
        'subtitle',
        'SUBTITLE_TRACK_FETCH_END',
        fields: <String, String>{
          'status': '$status',
          'bytes': '$bytes',
          'cues': '${cues.length}',
        },
      );
      if (!mounted) return;
      setState(() {
        _cues = cues;
        _loadingTrack = false;
        // قبل كده كان الفشل بيسكت: رد فاضي أو مش 200 كان بيسيب الشاشة من غير
        // ترجمة ومن غير أي كلمة، والمستخدم يفتكر إن الترجمات مش شغالة.
        if (status != 200) {
          _trackError = subtitleFailureText(
            isYouTube: widget.isYouTube,
            emptyReply: false,
          );
        } else if (cues.isEmpty) {
          _trackError = subtitleFailureText(
            isYouTube: widget.isYouTube,
            emptyReply: true,
          );
        }
      });
    } catch (_) {
      trace.log(
        'subtitle',
        'SUBTITLE_TRACK_FETCH_END',
        fields: <String, String>{'status': 'error'},
      );
      if (!mounted) return;
      setState(() {
        _loadingTrack = false;
        _trackError = widget.isYouTube
            ? 'مش عارف أحمّل الترجمة دي. الفيديو بيكمل عادي.'
            : subtitleFetchFailedMessage;
      });
    } finally {
      client.close(force: true);
    }
  }

  void _openTracks() {
    final tracks = _subtitles;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141615),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'الترجمة',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            ListTile(
              title: const Text('بدون ترجمة', style: TextStyle(fontSize: 13)),
              trailing: _track == null
                  ? const Icon(Icons.check, size: 18, color: SafiColors.gold)
                  : null,
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickTrack(null);
              },
            ),
            for (final track in tracks)
              ListTile(
                title: Text(track.label, style: const TextStyle(fontSize: 13)),
                trailing: _track?.code == track.code
                    ? const Icon(Icons.check, size: 18, color: SafiColors.gold)
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickTrack(track);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  /// التطبيق راح للخلفية: الصوت بيقف. من غير كده الفيديو بيكمّل شغّال
  /// ورا شاشة مقفولة.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      final controller = _controller;
      if (controller != null && controller.value.isPlaying) {
        unawaited(controller.pause());
        PlayTrace.instance.log(
          'PLAYER_BACKGROUND_PAUSE',
          fields: <String, String>{'state': state.name},
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // أي محاولة إعادة اتصال شغّالة بقت قديمة: نسختها بتتخلص ومابتنزلش
    // على شاشة اتقفلت.
    _reconnector.invalidate();
    // خرج وهو لسه مستني: الفحص الشغّال بيتلغي، مش بيفضل شغال في الخلفية.
    if (_resolving) widget.onCancelResolve?.call();
    _ticker?.cancel();
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: PlayerView(
        title: widget.title,
        quality: _quality,
        thumbnailUrl: widget.thumbnailUrl,
        ready: _ready && controller != null,
        buffering: _buffering,
        stalled: _stalled,
        error: _error,
        position: controller?.value.position ?? Duration.zero,
        duration: controller?.value.duration ?? Duration.zero,
        playing: controller?.value.isPlaying ?? false,
        cueText: _cueText,
        trackError: _trackError,
        loadingTrack: _loadingTrack,
        trackLabel: _track?.label,
        hasTracks: _subtitles.isNotEmpty,
        onPlayPause: () {
          if (controller == null) return;
          setState(() {
            controller.value.isPlaying ? controller.pause() : controller.play();
          });
        },
        onSeek: (value) {
          if (controller == null) return;
          controller.seekTo(value);
        },
        onPickTracks: _openTracks,
        onRetryTrack: () {
          final track = _track;
          if (track != null) unawaited(_pickTrack(track));
        },
        onClose: () => Navigator.of(context).pop(),
        video: _ready && controller != null
            ? AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              )
            : null,
      ),
    );
  }
}

/// مشغّل حقيقي ورا الواجهة اللي إعادة الاتصال بتتعامل معاها.
class _VideoHandle implements PlaybackHandle {
  _VideoHandle(this.controller);

  final VideoPlayerController controller;

  @override
  Future<void> initialize() => controller.initialize();

  @override
  Future<void> seekTo(Duration position) => controller.seekTo(position);

  @override
  Future<void> play() => controller.play();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> setSpeed(double speed) => controller.setPlaybackSpeed(speed);

  @override
  Future<void> setVolume(double volume) => controller.setVolume(volume);

  @override
  Future<void> dispose() => controller.dispose();

  @override
  Duration get position => controller.value.position;

  @override
  bool get isPlaying => controller.value.isPlaying;

  @override
  double get speed => controller.value.playbackSpeed;

  @override
  double get volume => controller.value.volume;
}

/// الشكل نفسه، من غير أي اعتماد على مشغّل حقيقي، عشان يتعرض ويتصور ويتختبر.
class PlayerView extends StatelessWidget {
  const PlayerView({
    super.key,
    required this.title,
    required this.ready,
    required this.position,
    required this.duration,
    required this.playing,
    required this.onPlayPause,
    required this.onSeek,
    required this.onPickTracks,
    required this.onRetryTrack,
    required this.onClose,
    this.quality,
    this.error,
    this.cueText,
    this.trackError,
    this.loadingTrack = false,
    this.trackLabel,
    this.hasTracks = false,
    this.video,
    this.buffering = false,
    this.stalled = false,
    this.thumbnailUrl,
  });

  final String title;
  final String? quality;
  final bool ready;
  final String? error;
  final Duration position;
  final Duration duration;
  final bool playing;
  final String? cueText;
  final String? trackError;
  final bool loadingTrack;
  final String? trackLabel;
  final bool hasTracks;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onPickTracks;

  /// «جرّب تاني» تحت سطر فشل الترجمة: بيعيد جلب نفس الملف.
  final VoidCallback onRetryTrack;
  final VoidCallback onClose;
  final Widget? video;

  /// الفيديو واقف مستني بيانات من الشبكة.
  final bool buffering;

  /// الاتصال قطع: بنحاول نرجّعه لوحدنا.
  final bool stalled;

  /// صورة الفيديو اللي بتتعرض وهي بتجهّز.
  final String? thumbnailUrl;

  /// اللي المستخدم بيشوفه قبل ما الفيديو يبقى جاهز: صورة الفيديو (لو عندنا)
  /// وحلقة الانتظار، وجملة بتقول إننا بنجهّز — سواء الرابط لسه بيتحل أو
  /// النسخة بتتجهّز. حلقة ساكتة لوحدها مش بتقول للمستخدم هو مستني إيه.
  Widget _loadingState() {
    const ring = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        WaitingRing(size: 34),
        SizedBox(height: 10),
        Text(
          'بنجهّز الفيديو…',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: SafiColors.text,
          ),
        ),
      ],
    );
    final image = thumbnailUrl;
    if (image == null || image.isEmpty) return ring;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image.network(
          image,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => const SizedBox.shrink(),
        ),
        const ColoredBox(color: Color(0x99000000)),
        Center(child: ring),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = duration.inMilliseconds == 0
        ? 1.0
        : duration.inMilliseconds.toDouble();
    final progress = (position.inMilliseconds / total).clamp(0.0, 1.0);
    return SafeArea(
      child: Stack(
        children: [
          Center(
            child:
                video ??
                (error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              error!,
                              textAlign: TextAlign.center,
                              style: SafiText.label,
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: onClose,
                              child: const Text('رجوع'),
                            ),
                          ],
                        ),
                      )
                    // نفس حلقة الانتظار الدهبية اللي في التطبيق كله، مش
                    // سبينر مختلف.
                    : _loadingState()),
          ),
          if (buffering && ready)
            // مؤشر الانتظار فوق الفيديو: الحركة الدهبية نفسها اللي في باقي
            // التطبيق، والنص بيقول إننا مستنيين الشبكة مش بنجهّز تنزيل.
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: const Color(0x66000000),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const BusyEmoji(size: 34),
                        const SizedBox(height: 8),
                        Text(
                          stalled
                              ? 'النت قطع، بنحاول نرجّع الفيديو…'
                              : 'بنستنى النت…',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: SafiColors.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (cueText != null)
            Positioned(
              left: 20,
              right: 20,
              bottom: ready ? 96 : 40,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    cueText!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 12,
            right: 12,
            top: 8,
            child: Row(
              children: [
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SafiText.label,
                  ),
                ),
                if (quality != null && quality!.isNotEmpty)
                  Text(quality!, style: SafiText.meta),
              ],
            ),
          ),
          if (ready)
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 12,
                      ),
                      activeTrackColor: SafiColors.gold,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: SafiColors.gold,
                    ),
                    child: Slider(
                      value: progress,
                      onChanged: (value) {
                        onSeek(Duration(milliseconds: (value * total).round()));
                      },
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: onPlayPause,
                        icon: Icon(
                          playing ? Icons.pause : Icons.play_arrow_rounded,
                          color: Colors.white,
                        ),
                      ),
                      if (hasTracks)
                        TextButton.icon(
                          onPressed: onPickTracks,
                          icon: const Icon(
                            Icons.subtitles_outlined,
                            size: 18,
                            color: SafiColors.gold,
                          ),
                          label: Text(
                            trackLabel ?? 'ترجمة',
                            style: SafiText.meta.copyWith(
                              color: SafiColors.gold,
                            ),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            'الفيديو ده مفيهوش ترجمة.',
                            style: SafiText.meta,
                          ),
                        ),
                      // سطر فشل الترجمة بياخد المساحة الفاضية كلها: الجملة
                      // في سطر أو اتنين، وزرار «جرّب تاني» جنبها. قبل كده كان
                      // Spacer بيزاحمه فالجملة كانت بتتقطع على تلات سطور.
                      if (trackError != null)
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Flexible(
                                child: Text(
                                  trackError!,
                                  style: SafiText.meta,
                                  textAlign: TextAlign.end,
                                ),
                              ),
                              TextButton(
                                onPressed: onRetryTrack,
                                child: Text(
                                  'جرّب تاني',
                                  style: SafiText.meta.copyWith(
                                    color: SafiColors.gold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        const Spacer(),
                        if (loadingTrack)
                          Text('بيحمّل الترجمة…', style: SafiText.meta),
                      ],
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
