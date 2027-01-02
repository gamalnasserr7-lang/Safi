import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../services/play_trace.dart';
import '../services/stream_probe.dart';
import '../services/reconnect.dart';
import '../services/player_logic.dart';
import '../services/pip_service.dart';
import '../services/playback_service.dart';
import '../services/stream_policy.dart';
import '../services/subtitles.dart';
import '../services/url_validator.dart';
import '../theme/app_theme.dart';
import '../widgets/busy_pulse.dart';
import '../widgets/waiting_ring.dart';
import '../services/caption_overlay.dart';
import '../widgets/player_controls.dart';
import '../widgets/player_landscape_controls.dart';
import '../widgets/subtitle_language_list.dart';
import '../widgets/player_chrome.dart';
import '../widgets/player_queue_drawer.dart';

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

/// إعداد «تخطي باللمس» اللي التطبيق بيحمّله من الإعدادات مرة واحدة.
/// المشغّل بيتفتح من تسع أماكن، فبدل ما نمرّر الإعداد في كل واحد منهم،
/// التطبيق بيحطه هنا والباقي بيقراه.
class PlayerSeekPrefs {
  PlayerSeekPrefs._();

  /// ثواني القفزة، ٠ = مقفولة. الافتراضي ١٠ ثواني زي المشغّلات التانية،
  /// والمستخدم يقدر يغيّرها من جوّه المشغّل.
  static int seconds = 10;

  /// بيتنادى لما المستخدم يغيّر الرقم من جوّه المشغّل، عشان يتحفظ.
  static ValueChanged<int>? onChanged;
}

/// «صوت في الخلفية» محفوظ على مستوى التطبيق: الشاشة بتقراه عند الفتح،
/// والتطبيق هو اللي بيحفظه. قبل كده كان حالة جوه الشاشة، فإعادة إنشاء
/// النشاط (قفل الشاشة، تغيير إعدادات) كانت بترجّعه مقفول.
class PlayerBackgroundPrefs {
  PlayerBackgroundPrefs._();

  static bool on = false;

  /// بيتنادى لما المستخدم يغيّرها من جوّه المشغّل، عشان تتحفظ.
  static ValueChanged<bool>? onChanged;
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
    this.queue = const <PlayerQueueItem>[],
    this.queueIndex = 0,
    this.backgroundAudio = false,
    this.vaulted = false,
    this.onOpenExternal,
  });

  /// فتح الملف بمشغّل تاني. بيتعرض بس لما الملف المحلي يفشل يفتح هنا،
  /// وبيتنادى بدوسة من المستخدم — مفيش فتح تلقائي لمشغّل برّه.
  final Future<void> Function()? onOpenExternal;

  /// «صوت في الخلفية» من إعدادات التنزيل (P7): بيفتح الخدمة الأمامية عشان
  /// الصوت يكمّل والشاشة مقفولة.
  final bool backgroundAudio;

  /// الفيديو من الخزنة: إشعار التشغيل بيبقى مخفي على شاشة القفل، وعنوانه
  /// عام. عنوان فيديو في الخزنة على شاشة قفل مقفولة هو تسريب.
  final bool vaulted;

  /// القايمة اللي بيتنقّل فيها المشغّل (المكتبة أو الطابور). فاضية = فيديو
  /// واحد، وأزرار التالي/السابق بتتقفل.
  final List<PlayerQueueItem> queue;
  final int queueIndex;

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

  /// الدرع من المشغّل: بياخد الموضع الحالي بالمللي ثانية، وبيتفتح بس لما
  /// يكون فيه ملف على الجهاز (المساعد بياخد ملف، مش بث).

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  // حالة التحكّم: كل واحدة ليها قرار في services/player_logic.dart.
  final PipService _pip = PipService();
  StreamSubscription<bool>? _pipModes;
  StreamSubscription<void>? _pipToggles;
  bool _pipSupported = false;
  bool _pipActive = false;

  /// المشغّل بيتصرف بنفسه مع الخلفية، والقرار كله في
  /// didChangeAppLifecycleState. من غير الخيار ده الإضافة بتوقف الفيديو
  /// بنفسها لما الشاشة تقفل، فالصوت يقطع مهما عملنا في الخدمة.
  final VideoPlayerOptions _videoOptions = VideoPlayerOptions(
    allowBackgroundPlayback: true,
    mixWithOthers: false,
  );

  /// آخر حالة مشغّل مسجّلة: playing/completed/error.
  String _lastStateKey = '';

  /// كام مرة اتسجل نهاية للمقطع في نفس الفتح.
  int _endedCount = 0;

  /// «صوت في الخلفية»: مفتاح من إعدادات التنزيل (P7). لسه مقفول افتراضيًا
  /// لحد ما الشاشة دي تتوصّل بالمفتاح الحقيقي.
  late bool _backgroundAudio = widget.backgroundAudio;
  final PlaybackServiceBridge _playback = PlaybackServiceBridge();
  StreamSubscription<String>? _playbackActions;
  late int _queueIndex = widget.queueIndex;
  bool _queueOpen = false;
  bool _handledEnd = false;
  double _speed = 1;
  int _tapSeekSeconds = PlayerSeekPrefs.seconds;
  PlayerRepeat _repeat = PlayerRepeat.off;
  VolumeState _volume = const VolumeState();
  // الافتراضي «معتدل»: مش بيملأ الشاشة ويقص نص الصورة، ومش بيسيب أشرطة
  // كبيرة. تفصيله في VideoFit.moderate.
  // مفيش زرار «احتواء» خلاص: الفيديو بيعرض بنسبته الطبيعية كاملة، من غير
  // قص ومن غير تكبير قسري. اللي أوسع من الشاشة بياخد أشرطة فوق وتحت،
  // واللي أطول بياخد أشرطة على الجانبين.
  final VideoFit _fit = VideoFit.contain;
  String? _error;
  bool _ready = false;
  // المشغّل بيشتغل من الشبكة: لما الاتصال يتقطع بنعرض «بنستنى النت» وبنجرّب
  // من نفس المكان لوحده، من غير ما المستخدم يدوس حاجة.
  bool _buffering = false;
  bool _stalled = false;
  // مؤقّت النوم: المستخدم بيختار مدة، والعدّاد بينزل، ولما يوصل صفر
  // المشغّل بيقفل. الوقت الباقي محسوب من [DateTime] مش من عدّاد ثواني:
  // الودجت بيتوقف عن الرسم في الخلفية، والعدّاد كان بيبطأ معاه.
  Duration? _sleepRemaining;
  /// آخر موضع جاي من مشغّل الخدمة (اللي بيشغّل والنشاط مقفول).
  int? _servicePositionMs;
  /// الصوت اتنقل للخدمة: لازم يترجّع للـengine لما نرجع للمقدمة.
  bool _handedOff = false;
  StreamSubscription<int>? _servicePositions;
  Timer? _sleepTicker;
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
    // الشاشة تفضل صاحية والمشغّل مفتوح: القفل التلقائي بيوقف الفيديو.
    unawaited(_pip.keepScreenOn(true));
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
            ? VideoPlayerController.file(
                File(_playUrl),
                videoPlayerOptions: _videoOptions,
              )
            : VideoPlayerController.networkUrl(
            Uri.parse(_playUrl),
            httpHeaders: _httpHeaders,
            formatHint: _playIsDash ? VideoFormat.dash : null,
            videoPlayerOptions: _videoOptions,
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
          videoPlayerOptions: _videoOptions,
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
    // صورة في صورة: لما النافذة تتقفل، الصوت بيوقف إلا لو المستخدم شغّل
    // «صوت في الخلفية» (P7). القرار من shouldPauseOnBackground.
    _pipModes = _pip.modeChanges.listen((active) {
      _pipActive = active;
      if (mounted) setState(() {});
      if (active) return;
      // أندرويد بيبعت inactive قبل ما يعلن إن النافذة المصغّرة فتحت، فالقرار
      // كان بيتاخد على الحالة القديمة والفيديو يقف جوه النافذة. بنستنى
      // لحظة، ولو النافذة بقت مفتوحة بنكمل من غير وقف.
      unawaited(_pauseIfPipReallyClosed());
    });
    _pipToggles = _pip.toggles.listen((_) => unawaited(_toggleFromPip()));
    // موضع مشغّل الخدمة: بنستخدمه لما نرجّع الصوت للـengine بعد القفل.
    _servicePositions = _playback.positions.listen((ms) => _servicePositionMs = ms);
    _playbackActions = _playback.actions.listen((action) async {
      switch (action) {
        case 'toggle':
          await _toggleFromPip();
        case 'next':
          await _stepQueue(1);
        case 'prev':
          await _stepQueue(-1);
        case 'ended':
          await _onEnded();
        case 'close':
          await _playback.stop();
          if (mounted) Navigator.of(context).maybePop();
      }
    });
    unawaited(_pip.supported().then((value) {
      if (mounted && value != _pipSupported) {
        setState(() => _pipSupported = value);
      }
    }));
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
        ? VideoPlayerController.file(
            File(_playUrl),
            videoPlayerOptions: _videoOptions,
          )
        : VideoPlayerController.networkUrl(
            Uri.parse(_playUrl),
            httpHeaders: _httpHeaders,
            formatHint: _playIsDash ? VideoFormat.dash : null,
            videoPlayerOptions: _videoOptions,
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
      // صوت في الخلفية مفتوح: الخدمة الأمامية بتفتح مع أول تشغيل، فالصوت
      // بيكمّل والشاشة مقفولة.
      if (_backgroundAudio) {
        await _playback.start(
          title: widget.title,
          playing: true,
          secret: widget.vaulted,
        );
      }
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
        // رسالة ExoPlayer ممكن تحتوي على الرابط نفسه (وفيها توقيع): بتتنضّف
        // قبل ما تدخل التقرير.
        'detail': redactText(message, limit: 400),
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
      PlayTrace.instance.log(
        buffering ? 'BUFFERING_BEGIN' : 'BUFFERING_END',
        fields: <String, String>{
          // local=1: الملف على الجهاز، فمفيش نت نستناه. السطر ده هو اللي
          // بيفرّق بين انتظار حقيقي وشاشة بتقول «بيستنى النت» على ملف محلي.
          'local': widget.isLocal ? '1' : '0',
          'pos_ms': '${value.position.inMilliseconds}',
          'playing': value.isPlaying ? '1' : '0',
        },
      );
      setState(() => _buffering = buffering);
    }
    // حالة المشغّل نفسها: isPlaying و isCompleted بيتغيروا من غير أي حدث من
    // إحنا، وPLAYER_ENDED بيتكرر لما isCompleted يرجّع false. السطر ده
    // بيقول مين غيّر إيه، ومعاه نص خطأ المشغّل لو موجود.
    final stateKey = '${value.isPlaying}/${value.isCompleted}/'
        '${value.hasError}';
    if (stateKey != _lastStateKey) {
      _lastStateKey = stateKey;
      PlayTrace.instance.log(
        'PLAYER_STATE',
        fields: <String, String>{
          'local': widget.isLocal ? '1' : '0',
          'playing': value.isPlaying ? '1' : '0',
          'completed': value.isCompleted ? '1' : '0',
          'error': value.hasError ? '1' : '0',
          'pos_ms': '${value.position.inMilliseconds}',
          'dur_ms': '${value.duration.inMilliseconds}',
          'why': value.hasError
              ? (value.errorDescription ?? '-').toString().substring(
                  0,
                  (value.errorDescription ?? '-').toString().length.clamp(0, 120),
                )
              : '-',
        },
      );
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
    // آخر المقطع: كل وضع ليه نتيجة (وقف/إعادة/التالي). من غير السطر ده
    // الفيديو كان بيقف على آخر إطار ومفيش حاجة بتحصل.
    if (value.isCompleted && !_handledEnd) {
      _handledEnd = true;
      _endedCount += 1;
      PlayTrace.instance.log(
        'PLAYER_ENDED',
        fields: <String, String>{
          'repeat': _repeat.name,
          'index': '$_queueIndex',
          'queue': '${widget.queue.length}',
          'local': widget.isLocal ? '1' : '0',
          // العدّاد بيفضح التكرار: أكتر من مرة في نفس الفتح معناه إن
          // isCompleted بيرجع false ويحصل تاني، مش إن الفيديو خلص.
          'count': '$_endedCount',
          'pos_ms': '${value.position.inMilliseconds}',
        },
      );
      unawaited(_onEnded());
    } else if (!value.isCompleted) {
      _handledEnd = false;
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
      if (_playIsLocal) {
        // ملف على الجهاز: مفيش نت نستناه، فحلقة الانتظار كانت بتفضل
        // بتلف للأبد من غير رسالة. بنقولها صريحة، وبنسيب له طريق يفتح
        // الملف بمشغّل تاني لو حابب.
        PlayTrace.instance.log(
          'LOCAL_OPEN_FAILED',
          fields: <String, String>{
            'why': (value.errorDescription ?? '-').toString().substring(
              0,
              (value.errorDescription ?? '-').toString().length.clamp(0, 120),
            ),
            'pos_ms': '${value.position.inMilliseconds}',
          },
        );
        setState(() {
          _buffering = false;
          _stalled = false;
          _error = widget.onOpenExternal == null
              ? 'الملف ده مش بيتشغّل جوه التطبيق.'
              : 'الملف ده مش بيتشغّل جوه التطبيق. جرّب تفتحه بمشغّل تاني.';
        });
        return;
      }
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
    // تركة من غير رابط مش «قابلة للتشغيل» حتى لو اللغة موجودة في القايمة.
    if (!track.playable || url == null || url.isEmpty) {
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
            // العربي الأول، بعده الإنجليزي، والباقي ورا «المزيد» في نفس
            // الشيت — نفس ترتيب شيت التنزيل بالظبط.
            SubtitleLanguageList(
              tracks: tracks,
              rowBuilder: (rowContext, track) => ListTile(
                title: Text(track.label, style: const TextStyle(fontSize: 13)),
                trailing: _track?.code == track.code
                    ? const Icon(Icons.check, size: 18, color: SafiColors.gold)
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickTrack(track);
                },
              ),
              moreRowBuilder: (rowContext, expanded, onTap) => ListTile(
                title: Text(
                  expanded ? 'أقل' : 'المزيد',
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: SafiColors.muted,
                ),
                onTap: onTap,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// التطبيق راح للخلفية: الصوت بيقف. من غير كده الفيديو بيكمّل شغّال
  /// تسليم الصوت لمشغّل الخدمة: بناخد الموضع والسرعة، بنفتح الرابط جوه
  /// الخدمة، وبنوقف الـengine. من هنا الشاشة ممكن تتقفل أو النشاط يتقتل
  /// والصوت مكمّل، لأن المشغّل بقى في الخدمة الأمامية مش في الـengine.
  Future<void> _handOffToService() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    final at = controller.value.position;
    // بنوقف الـengine الأول: لو اشتغل الاتنين مع بعض، الصوت بيطلع مرتين
    // لمدة ثانية. ولو الخدمة رفضت، بنرجّع الـengine على طول.
    await controller.pause();
    final started = await _playback.prepare(
      url: _playUrl,
      title: widget.title,
      position: at,
      speed: _speed,
      playing: true,
      secret: widget.vaulted,
    );
    if (!started) {
      PlayTrace.instance.log(
        'BG_HANDOFF',
        fields: <String, String>{'ok': '0', 'pos_ms': '${at.inMilliseconds}'},
      );
      await controller.play();
      return;
    }
    _handedOff = true;
    _servicePositionMs = at.inMilliseconds;
    PlayTrace.instance.log(
      'BG_HANDOFF',
      fields: <String, String>{
        'pos_ms': '${at.inMilliseconds}',
        'speed': '$_speed',
        'local': _playIsLocal ? '1' : '0',
        'ok': '1',
        'secret': widget.vaulted ? '1' : '0',
      },
    );
  }

  /// رجوع الصوت للـengine: بنوقف مشغّل الخدمة، بنزحلق الفيديو على آخر
  /// موضع وصله، وبنكمّل. لو حصل فشل في أي خطوة، الفيديو بيفضل على حاله.
  Future<void> _handBackToEngine() async {
    if (!_handedOff) return;
    _handedOff = false;
    final controller = _controller;
    final at = Duration(milliseconds: _servicePositionMs ?? 0);
    await _playback.playerPause();
    PlayTrace.instance.log(
      'BG_HANDOFF_BACK',
      fields: <String, String>{
        'pos_ms': '${at.inMilliseconds}',
        'ready': controller == null ? '0' : '1',
      },
    );
    if (controller == null) return;
    if (at > Duration.zero) await controller.seekTo(at);
    await controller.play();
  }

  /// التطبيق راح للخلفية أو رجع.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // الخروج بيوقف بس لما «صوت في الخلفية» مقفول والـPiP مش مفتوح.
      // قبل كده كان بيوقف دايمًا: المستخدم يفتح نافذة صغيرة أو يسمع وهو
      // شاشة مقفولة، والصوت يقف من غير سبب.
      final controller = _controller;
      final route = backgroundAudioRoute(
        backgroundAudio: _backgroundAudio,
        pipActive: _pipActive,
        playing: controller?.value.isPlaying ?? false,
        serviceReady: true,
      );
      if (route == BackgroundAudioRoute.handOffToService) {
        unawaited(_handOffToService());
      }
      final shouldPause = route == BackgroundAudioRoute.pauseEngine;
      if (shouldPause && controller != null && controller.value.isPlaying) {
        unawaited(controller.pause());
        PlayTrace.instance.log(
          'PLAYER_BACKGROUND_PAUSE',
          fields: <String, String>{'state': state.name, 'pip': _pipActive ? '1' : '0'},
        );
      } else {
        PlayTrace.instance.log(
          'PLAYER_BACKGROUND_KEEP',
          fields: <String, String>{
            'state': state.name,
            'pip': _pipActive ? '1' : '0',
            'bg': _backgroundAudio ? '1' : '0',
          },
        );
        if (_backgroundAudio) {
          // السطر ده هو اللي بيثبت إن الشاشة اتقفلت والصوت لسه شغّال.
          // قفل الاستيقاظ بيتقري من الخدمة نفسها: رقم ثابت في الواجهة
          // بيخلي أثر كل جهاز كذبة.
          unawaited(_playback.state().then((native) {
            PlayTrace.instance.log(
              'BG_AUDIO_SERVICE',
              fields: <String, String>{
                'started': native['started'] ?? '0',
                'wakelock': native['wakelock'] ?? 'unknown',
                'playing': native['playing'] ?? '0',
                // الحقيقة من الخدمة نفسها: بعد التسليم الـengine متوقف،
                // وقراءة isPlaying منه كانت بتقول ٠ دايمًا.
                'screen_off_kept':
                    ((native['playing'] ?? '0') == '1') ? '1' : '0',
                'secret': native['secret'] ?? (widget.vaulted ? '1' : '0'),
              },
            );
          }));
          unawaited(_syncPlaybackService());
        }
      }
      return;
    }
    // رجعنا للمقدمة: لو الصوت كان مسلّم للخدمة، بيرجع للـengine من نفس
    // الموضع اللي وصل له.
    if (state == AppLifecycleState.resumed) {
      unawaited(_handBackToEngine());
    }
  }

  @override
  void dispose() {
    // العلم بيتشال مع الخروج من المشغّل، مش مع وقفة مؤقتة.
    unawaited(_pip.keepScreenOn(false));
    _pipModes?.cancel();
    _pipToggles?.cancel();
    _pip.dispose();
    _playbackActions?.cancel();
    unawaited(_playback.stop());
    _playback.dispose();
    WidgetsBinding.instance.removeObserver(this);
    // أي محاولة إعادة اتصال شغّالة بقت قديمة: نسختها بتتخلص ومابتنزلش
    // على شاشة اتقفلت.
    _reconnector.invalidate();
    // خرج وهو لسه مستني: الفحص الشغّال بيتلغي، مش بيفضل شغال في الخلفية.
    if (_resolving) widget.onCancelResolve?.call();
    _ticker?.cancel();
    _sleepTicker?.cancel();
    unawaited(_servicePositions?.cancel() ?? Future<void>.value());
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
      body: Stack(
        children: [
          PlayerView(
        title: widget.title,
        quality: _quality,
        thumbnailUrl: widget.thumbnailUrl,
        ready: _ready && controller != null,
        buffering: _buffering,
        stalled: _stalled,
        // الوضع الأفقي: الشريط بيترسم بترتيب المرجع. الرأسي زي ما هو.
        landscape:
            MediaQuery.of(context).size.width > MediaQuery.of(context).size.height,
        sleepRemaining: _sleepRemaining,
        onSleepTimer: _setSleepTimer,
        error: _error,
        pipActive: _pipActive,
        onOpenExternal: widget.onOpenExternal,
        position: controller?.value.position ?? Duration.zero,
        duration: controller?.value.duration ?? Duration.zero,
        playing: controller?.value.isPlaying ?? false,
        cueText: _cueText,
        videoAspect: (controller != null &&
                controller.value.size.width > 0 &&
                controller.value.size.height > 0)
            ? controller.value.size.width / controller.value.size.height
            : null,
        trackError: _trackError,
        loadingTrack: _loadingTrack,
        trackLabel: _track?.label,
        hasTracks: _subtitles.isNotEmpty,
        onPlayPause: () {
          if (controller == null) return;
          setState(() {
            controller.value.isPlaying ? controller.pause() : controller.play();
          });
          // الحالة الجديدة بتتنقل للجانب الأصلي: الأزرار جوه النافذة
          // المصغّرة وقرار الدخول التلقائي بيعتمدوا عليها.
          _syncAutoPip(playing: controller.value.isPlaying);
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
        speed: _speed,
        tapSeekSeconds: _tapSeekSeconds,
        onTapSeekSeconds: (value) {
          setState(() => _tapSeekSeconds = value);
          PlayerSeekPrefs.seconds = value;
          PlayerSeekPrefs.onChanged?.call(value);
        },
        onSpeed: _cycleSpeed,
        repeat: _repeat,
        onRepeat: _cycleRepeat,
        volume: _volume,
        onMute: _toggleMute,
        fit: _fit,
        onFit: null,
        onRotate: _toggleOrientation,
        queueLength: widget.queue.length,
        onPrev: widget.queue.isEmpty
            ? null
            : () => unawaited(_stepQueue(-1)),
        onNext: widget.queue.isEmpty
            ? null
            : () => unawaited(_stepQueue(1)),
        onQueue: widget.queue.isEmpty
            ? null
            : () => setState(() => _queueOpen = !_queueOpen),
        onPip: _pipSupported ? () => unawaited(_enterPip()) : null,
        backgroundAudio: _backgroundAudio,
        onBackgroundAudio: () => unawaited(_toggleBackgroundAudio()),
        video: _ready && controller != null
            ? ClipRect(
                child: Transform.scale(
                  // معتدل = احتواء مكبّر ١.٢٥: الصورة أكبر من الاحتواء بشريط
                  // قص ضيق من الجناب، وبعيدة عن إنها تملأ وتقص نص الصورة.
                  // التقريب بتاع «معتدل» بيقص جناب الصورة، وده مش مقبول
                  // في نافذة مصغّرة الغرض منها تعرض الفيديو زي ما هو.
                  scale: (_fit == VideoFit.moderate && !_pipActive)
                      ? moderateZoom
                      : 1.0,
                  child: FittedBox(
                    // وضع الصورة: معتدل (افتراضي)، احتواء (كامل)، ملء
                    // (بيغطي)، أو تقريب.
                    fit: switch (_fit) {
                      VideoFit.moderate || VideoFit.contain => BoxFit.contain,
                      VideoFit.cover => BoxFit.cover,
                      VideoFit.fill => BoxFit.fill,
                    },
                    child: SizedBox(
                      width: controller.value.size.width,
                      height: controller.value.size.height,
                      child: VideoPlayer(controller),
                    ),
                  ),
                ),
              )
            : null,
          ),
          if (_queueOpen && widget.queue.isNotEmpty)
            PlayerQueueDrawer(
              items: widget.queue,
              currentIndex: _queueIndex,
              onPick: (index) => unawaited(_playQueueIndex(index)),
              onClose: () => setState(() => _queueOpen = false),
            ),
        ],
      ),
    );
  }

  /// وقفة الخروج من النافذة المصغّرة: القرار على حالة النظام وقت السؤال.
  ///
  /// أندرويد بيبعت «inactive» قبل ما يعلن إن النافذة فتحت، فالمؤقت (٤٥٠ مللي)
  /// كان بيقرّر على تخمين: لو الجهاز اتأخر شوية الفيديو يقف جوّه النافذة،
  /// ولو الحالة اتقلبت بعد المؤقت القرار يبقى غلط برضه. السؤال
  /// `isInPictureInPictureMode` بيرجّع الحقيقة، ومفيش انتظار.
  Future<void> _pauseIfPipReallyClosed() async {
    final active = await _pip.isActive();
    if (!mounted) return;
    if (active || _pipActive) return;
    if (shouldPauseOnBackground(backgroundAudio: _backgroundAudio, pipActive: false)) {
      await _controller?.pause();
    }
  }

  /// بينادي على الجانب الأصلي بحالة «افتح النافذة لوحدك لما أخرج».
  void _syncAutoPip({bool? playing}) {
    final controller = _controller;
    if (!_pipSupported || controller == null) return;
    // المستخدم فتح «صوت في الخلفية» بنفسه: الخروج من التطبيق المفروض
    // يكمّل صوت، مش يفتح نافذة مصغّرة. الدخول التلقائي بيتقفل.
    if (_backgroundAudio) return;
    final size = controller.value.size;
    final width = size.width.round();
    final height = size.height.round();
    unawaited(
      _pip.autoEnter(
        on: true,
        width: width > 0 ? width : 16,
        height: height > 0 ? height : 9,
        playing: playing ?? controller.value.isPlaying,
      ),
    );
  }

  Future<void> _toggleFromPip() async {
    final controller = _controller;
    if (controller == null) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
    await _pip.update(playing: controller.value.isPlaying);
    await _syncPlaybackService();
  }

  /// زرار السماعة: بيشغّل/بيقفل «صوت في الخلفية» من المشغّل نفسه.
  ///
  /// القاعدة: الصوت بيكمل والشاشة مقفولة لما السماعة مفتوحة. ومفتوح =
  /// خدمة أمامية شغالة + إشعار بأزرار. الزرار بيعرض الحالة بنفسه، والقرار
  /// في `didChangeAppLifecycleState` بيقرا نفس القيمة دي.
  Future<void> _toggleBackgroundAudio() async {
    final next = !_backgroundAudio;
    setState(() => _backgroundAudio = next);
    PlayerBackgroundPrefs.on = next;
    PlayerBackgroundPrefs.onChanged?.call(next);
    PlayTrace.instance.log(
      'PLAYER_BG_AUDIO',
      fields: <String, String>{'on': next ? '1' : '0'},
    );
    if (next) {
      final playing = _controller?.value.isPlaying ?? false;
      await _playback.start(
        title: widget.title,
        playing: playing,
        secret: widget.vaulted,
      );
    } else {
      await _playback.stop();
    }
  }

  /// الخدمة الأمامية بتتفتح بس لما «صوت في الخلفية» مفتوح: من غير كده
  /// إشعار تشغيل دايم على شاشة المستخدم بلا سبب.
  Future<void> _syncPlaybackService() async {
    if (!_backgroundAudio) return;
    // بعد التسليم، الخدمة هي اللي ماسكة التشغيل والـengine متوقف عمدًا.
    // قراءة isPlaying من الـengine ساعتها كانت بتبعت «واقف» للخدمة اللي
    // لسه بدأت، فتقفل، ويرجع يفتحها — ping-pong على شاشة مقفولة.
    final playing = _handedOff ? null : (_controller?.value.isPlaying ?? false);
    await _playback.update(
      title: widget.title,
      playing: playing,
      secret: widget.vaulted,
    );
  }

  /// دخول صورة في صورة من زرار في المشغّل.
  Future<void> _enterPip() async {
    final controller = _controller;
    final size = controller?.value.size;
    final ok = await _pip.enter(
      width: size == null || size.width <= 0 ? 16 : size.width.round(),
      height: size == null || size.height <= 0 ? 9 : size.height.round(),
      playing: controller?.value.isPlaying ?? false,
    );
    PlayTrace.instance.log('PIP_ENTER', fields: <String, String>{'ok': ok ? '1' : '0'});
  }

  /// تشغيل عنصر تاني من القايمة: نفس المشغّل، مصدر جديد.
  Future<void> _playQueueIndex(int index) async {
    if (index < 0 || index >= widget.queue.length) return;
    final item = widget.queue[index];
    setState(() {
      _queueIndex = index;
      _queueOpen = false;
      _error = null;
      _ready = false;
    });
    setState(() {
      _resolvedUrl = item.url;
      _resolvedLocal = item.isLocal;
      _resolvedSubtitles = const <SubtitleTrack>[];
      _resolvedQuality = item.quality;
      _resolvedDash = false;
      _resolvedHeaders = const <String, String>{};
    });
    await _open();
  }

  /// التالي/السابق في القايمة (نفس قاعدة الدرج).
  Future<void> _stepQueue(int delta) async {
    final next = queueStep(
      index: _queueIndex,
      delta: delta,
      length: widget.queue.length,
      repeatAll: _repeat == PlayerRepeat.all,
    );
    if (next == null) return;
    await _playQueueIndex(next);
  }

  /// آخر المقطع: القرار من `onTrackEnded`، والتنفيذ هنا.
  Future<void> _onEnded() async {
    final controller = _controller;
    switch (onTrackEnded(_repeat)) {
      case EndOfTrack.stop:
        await controller?.pause();
      case EndOfTrack.replaySame:
        await controller?.seekTo(Duration.zero);
        await controller?.play();
      case EndOfTrack.nextTrack:
        final next = queueStep(
          index: _queueIndex,
          delta: 1,
          length: widget.queue.length,
          repeatAll: true,
        );
        if (next == null) {
          await controller?.pause();
          return;
        }
        await _playQueueIndex(next);
    }
  }

  /// سرعة التشغيل: لفة على 0.5 / 0.75 / 1 / 1.25 / 1.5 / 2.
  Future<void> _cycleSpeed() async {
    final next = nextSpeed(_speed);
    setState(() => _speed = next);
    final controller = _controller;
    if (controller != null) await controller.setPlaybackSpeed(next);
  }

  void _cycleRepeat() => setState(() => _repeat = nextRepeat(_repeat));

  /// كتم/فك: المستوى اللي كان قبل الكتم بيرجع زي ما هو.
  Future<void> _toggleMute() async {
    final next = _volume.toggled();
    setState(() => _volume = next);
    final controller = _controller;
    if (controller != null) await controller.setVolume(next.effective);
  }

  /// مؤقّت النوم: مدة اختارها المستخدم، وعدّاد تنازلي، ولما يوصل صفر
  /// المشغّل بيقفل. null = مقفول.
  ///
  /// الوقت الباقي بيتحسب من [DateTime] كل ثانية، فلو النظام جمّد التطبيق
  /// شوية العدّاد مايغلطش، والوصول للصفر بيقفل المشغّل مرة واحدة.
  void _setSleepTimer(Duration? length) {
    // بس مؤقت النوم بيتقفل هنا. كان فيه سطر بيلغي اشتراك مواضع التشغيل
    // (‎_servicePositions‎) — نفس السطر اللي في dispose — فمجرد ما المستخدم
    // يظبط المؤقت، شريط التقدّم بيقف ومابيتحدّثش تاني.
    _sleepTicker?.cancel();
    _sleepTicker = null;
    if (length == null) {
      setState(() => _sleepRemaining = null);
      PlayTrace.instance.log('SLEEP_TIMER_OFF');
      return;
    }
    final deadline = DateTime.now().add(length);
    setState(() => _sleepRemaining = length);
    PlayTrace.instance.log(
      'SLEEP_TIMER_ON',
      fields: <String, String>{'minutes': '${length.inMinutes}'},
    );
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        _sleepTicker?.cancel();
        _sleepTicker = null;
        setState(() => _sleepRemaining = null);
        PlayTrace.instance.log('SLEEP_TIMER_FIRED');
        // الوقت خلص: المشغّل بيقفل. النافذة المصغّرة مش شاشة المشغّل،
        // فبنقفلها هي كمان لو لسه مفتوحة.
        if (mounted) Navigator.of(context).pop();
        return;
      }
      setState(() => _sleepRemaining = left);
    });
  }

  /// تدوير الشاشة: أفقي ↔ حر. الوضع الحر بيرجّع الشاشة لاتجاه الجهاز،
  /// والتدوير التاني بيثبّتها على الاتجاه اللي هي فيه دلوقتي.
  Future<void> _toggleOrientation() async {
    final media = MediaQuery.of(context);
    final landscape = media.size.width > media.size.height;
    try {
      await SystemChrome.setPreferredOrientations(
        landscape
            ? const <DeviceOrientation>[DeviceOrientation.portraitUp]
            : const <DeviceOrientation>[
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ],
      );
    } catch (_) {
      // منصة مابتدعمش تثبيت الاتجاه: مفيش حاجة نعملها.
    }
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
    this.pipActive = false,
    this.onOpenExternal,
    this.cueText,
    this.trackError,
    this.loadingTrack = false,
    this.trackLabel,
    this.hasTracks = false,
    this.video,
    this.videoAspect,
    this.buffering = false,
    this.stalled = false,
    this.thumbnailUrl,
    this.speed = 1,
    this.tapSeekSeconds = 0,
    this.onTapSeekSeconds,
    this.onSpeed,
    this.repeat = PlayerRepeat.off,
    this.onRepeat,
    this.volume = const VolumeState(),
    this.onMute,
    this.fit = VideoFit.contain,
    this.onFit,
    this.onRotate,
    this.onPrev,
    this.onNext,
    this.onQueue,
    this.queueLength = 0,
    this.onPip,
    this.backgroundAudio = false,
    this.onBackgroundAudio,
    this.landscape = false,
    this.sleepRemaining,
    this.onSleepTimer,
  });

  /// الشاشة بتقول إن الوضع أفقي: ساعتها الشريط بيترسم بترتيب المرجع.
  /// الرأسي (الافتراضي) مالوش أي تغيير.
  final bool landscape;

  /// الوقت الباقي من مؤقّت النوم، أو null لو مقفول. العدّاد في الشاشة،
  /// والودجت بيرسمه وبيبلّغ عن المدة المختارة.
  final Duration? sleepRemaining;
  final ValueChanged<Duration?>? onSleepTimer;

  /// زرار «صورة في صورة»: بيظهر بس لو الجهاز بيدعمها.
  final VoidCallback? onPip;

  /// «صوت في الخلفية»: الصوت يكمّل والشاشة مقفولة.
  final bool backgroundAudio;
  final VoidCallback? onBackgroundAudio;

  /// الدرع من المشغّل: الموضع الحالي بالمللي ثانية.

  /// عدد عناصر القايمة: الدرج بيظهر بس لما يكون فيه أكتر من واحد.
  final int queueLength;
  final VoidCallback? onQueue;

  final double speed;

  /// ثواني القفزة باللمس على جنب الفيديو (٠ = مقفولة).
  final int tapSeekSeconds;
  final ValueChanged<int>? onTapSeekSeconds;
  final VoidCallback? onSpeed;
  final PlayerRepeat repeat;
  final VoidCallback? onRepeat;
  final VolumeState volume;
  final VoidCallback? onMute;
  final VideoFit fit;
  final VoidCallback? onFit;
  final VoidCallback? onRotate;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  final String title;
  final String? quality;
  final bool ready;
  final String? error;

  /// جوه النافذة المصغّرة: الواجهة بتتشال كلها، لأن النظام بيرسم أزراره.
  final bool pipActive;

  /// فتح بمشغّل تاني: بيتعرض بس مع رسالة خطأ، ودوسة المستخدم هي اللي
  /// بتناديه.
  final Future<void> Function()? onOpenExternal;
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

  /// نسبة عرض الفيديو لطوله. الكابشن بيقعد ١٠.٥٪ فوق حرف الصورة نفسه،
  /// وده اللي بيخلي مكانه هو هو في الأفقي والرأسي. null = بنحسب على
  /// المساحة كلها.
  final double? videoAspect;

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
    // الترجمة بحجم ثابت (مش بتكبر مع خط النظام) وبتتحط جوّه مجموعة
    // الأدوات لما الشريط يظهر، فبتفضل لازقة فيه مهما كان مقاس الشاشة.
    final Widget? caption = cueText == null
        ? null
        : MediaQuery.withNoTextScaling(
            child: Center(
            child: Container(
              key: const ValueKey<String>('player-caption'),
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                // نفس شكل الإظهار: أسود بـ٦٠% تعتيم، على قد الكلام، بحواف
                // مستديرة صغيرة.
                color: Colors.black.withValues(alpha: 0.60),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                cueText!,
                textAlign: TextAlign.center,
                // سطرين وبس: الترجمة الطويلة كانت بتكبر لحد ما تغطي الصورة
                // وتزق عمود الأدوات. الباقي بيتقطع بنقط.
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          );
    // مساحة المشغّل بعد الـSafeArea، ومنها مكان الكابشن: ١٠.٥٪ من ارتفاع
    // الصورة المعروضة فوق حرفها السفلي — نفس نسبة الإظهار بالظبط.
    final media = MediaQuery.of(context);
    final areaWidth = media.size.width;
    final areaHeight =
        media.size.height - media.padding.top - media.padding.bottom;
    var shownHeight = areaHeight;
    final aspect = videoAspect;
    if (aspect != null && aspect > 0 && areaWidth > 0) {
      final contained = areaWidth / aspect;
      if (contained < areaHeight) shownHeight = contained;
    }
    // النافذة المصغّرة: الفيديو لوحده، من غير أي واجهة من عندنا. النظام
    // بيرسم أزراره فوقه، وأي شريط أو كابشن بنرسمه بيبان جزء من التطبيق.
    if (pipActive) {
      return ColoredBox(
        color: Colors.black,
        child: video ?? const SizedBox.expand(),
      );
    }
    final letterbox = (areaHeight - shownHeight) / 2;
    final captionBottom = (letterbox < 0 ? 0.0 : letterbox) +
        shownHeight * kCaptionBottomMargin;
    return SafeArea(
      // شريط الأدوات بيدير نفسه: إخفاء بعد ٣ ثواني، لمسة تظهره،
      // وقفل لمس بيمنع أي لمسة بالغلط.
      child: PlayerChrome(
        captionBottom: captionBottom,
        playing: playing,
        // في الأفقي زرار القفل مكانه السطر الأخير من الشريط، والحافة
        // بتفضل فاضية إلا وهو مقفول.
        lockPlacement:
            landscape ? LockPlacement.onlyWhenLocked : LockPlacement.always,
        tapSeek: tapSeekSeconds,
        onTapSeek: (delta) {
          if (duration <= Duration.zero) return;
          var target = position + Duration(seconds: delta);
          if (target < Duration.zero) target = Duration.zero;
          if (target > duration) target = duration;
          onSeek(target);
        },
        // الترجمة بقت فوق الشريط مش جوّاه: بتفضل ظاهرة وهو مخفي.
        // الترجمة بحجم ثابت: مش بتكبر مع خط النظام زي باقي الواجهة، لأن
        // حجمها في الصورة قرار تصميم مش قابلية قراءة — ولو كبرت بتبقى
        // سطرين وتغطي الصورة.
        alwaysOnTop: caption,
        // جوه النافذة المصغّرة مفيش واجهة من عندنا خالص: النظام بيرسم
        // أزراره، وأي ودجت كانت بتتراكب عليها.
        pipActive: pipActive,
        overlay: (context, visible, locked, wake, toggleLock) {
          // الأفقي: الصورة اللي المستخدم باعتها مرجع. الرأسي زي ما هو
          // بالحرف — نفس الـStack اللي كان.
          if (landscape) {
            return PlayerLandscapeControls(
              title: title,
              quality: quality,
              playing: playing,
              position: position,
              duration: duration,
              onSeek: onSeek,
              onPlayPause: onPlayPause,
              onClose: onClose,
              speed: speed,
              onSpeed: onSpeed ?? () {},
              volume: volume,
              onMute: onMute ?? () {},
              onRotate: onRotate,
              locked: locked,
              onLock: toggleLock,
              sleepRemaining: sleepRemaining,
              onSleepTimer: onSleepTimer ?? (_) {},
              onPrev: onPrev,
              onNext: onNext,
              onFit: onFit,
              onTracks: hasTracks ? onPickTracks : null,
              trackLabel: trackLabel,
              noTracks: !hasTracks,
              backgroundAudio: backgroundAudio,
              onBackgroundAudio: onBackgroundAudio,
              onPip: onPip,
              onQueue: onQueue,
              repeat: repeat,
              onRepeat: onRepeat,
              tapSeekSeconds: tapSeekSeconds,
              onTapSeekSeconds: onTapSeekSeconds,
              trackError: trackError,
              onRetryTrack: onRetryTrack,
              loadingTrack: loadingTrack,
            );
          }
          return Stack(
          children: [
          // تدرّج خفيف فوق وتحت: الأزرار والكلام بيتقروا على أي إطار فاتح،
          // من غير ما نغطّي الفيديو نفسه.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 96,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Colors.black.withValues(alpha: 0.55),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 210,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: <Color>[
                      Colors.black.withValues(alpha: 0.72),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            // شريط علوي بيسيب مساحة شريط الحالة: على الجهاز الحقيقي
            // العنوان وزرار القفل كانوا لازقين في الحافة.
            top: 8 + MediaQuery.viewPaddingOf(context).top,
            child: Row(
              children: [
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
                Expanded(
                  // العنوان بياخد السطر، والجودة سطر صغير تحته: قبل كده كانت
                  // جنبه على نفس السطر وبتاكل مساحته فيتقطع هو.
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SafiText.label,
                      ),
                      if (quality != null && quality!.isNotEmpty)
                        Text(
                          quality!,
                          style: SafiText.meta.copyWith(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                    ],
                  ),
                ),
                // زرار «وضع الصورة» اتشال: الفيديو بيعرض بنسبته الطبيعية
                // كاملة، فمفيش وضع تاني يختاره المستخدم.
                if (onPip != null)
                  IconButton(
                    key: const ValueKey<String>('player-pip-button'),
                    onPressed: onPip,
                    icon: const Icon(
                      Icons.picture_in_picture_alt_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                    tooltip: 'صورة في صورة',
                  ),
                if (onQueue != null)
                  IconButton(
                    key: const ValueKey<String>('player-queue-button'),
                    onPressed: onQueue,
                    icon: const Icon(
                      Icons.playlist_play_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    tooltip: 'القايمة',
                  ),
              ],
            ),
          ),
          if (ready)
            Positioned(
              left: 12,
              right: 12,
              // آخر صف أدوات (زي «احتواء») كان بيتقطع في الحافة: المسافة
              // بقت أكبر + ارتفاع شريط التنقّل السفلي.
              // مساحة تحت مجموعة الأدوات: الشريط مايلزقش في حافة الشاشة
              // ولا في شريط التنقّل.
              bottom: 20 + MediaQuery.viewPaddingOf(context).bottom,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // الشريط بقى هو نفسه اللي بيرسم فقاعة الوقت وقت السحب
                  // والساعتين على الطرفين.
                  // حالة الترجمة سطر لوحده فوق الشريط: في صف الأدوات كانت
                  // بتزاحم الأزرار وتفيض في العرض الضيق.
                  PlayerSeekBar(
                    position: position,
                    duration: duration,
                    onSeek: onSeek,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      // Expanded مهم هنا: شريط الأدوات جواه Spacer، وSpacer
                      // جوه ابن Row من غير Expanded بياخد عرض لانهائي في
                      // الديبج (Assertion) وصفر في الريلز — يعني الشريط
                      // بيطلع غلط في النسخة اللي بتتوزّع من غير ما حد يشوف
                      // خطأ.
                      Expanded(
                        child: PlayerControlBar(
                          playing: playing,
                          onTracks: hasTracks ? onPickTracks : null,
                          quality: quality,
                          tapSeekSeconds: tapSeekSeconds,
                          onTapSeekSeconds: onTapSeekSeconds,
                          trackLabel: trackLabel,
                          noTracks: !hasTracks,
                          onPlayPause: onPlayPause,
                          speed: speed,
                          onSpeed: onSpeed ?? () {},
                          repeat: repeat,
                          onRepeat: onRepeat ?? () {},
                          volume: volume,
                          onMute: onMute ?? () {},
                          backgroundAudio: backgroundAudio,
                          onBackgroundAudio: onBackgroundAudio,
                          fit: fit,
                          onFit: onFit ?? () {},
                          onRotate: onRotate,
                          onPrev: onPrev,
                          onNext: onNext,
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
                      else if (loadingTrack)
                        // من غير Spacer: شريط الأدوات نفسه بقى Expanded،
                        // وSpacer تاني كان بياخد نص العرض ويزحلق الشريط
                        // لليمين (٣٦٦ بقت ١٨٣).
                        Text('بيحمّل الترجمة…', style: SafiText.meta),
                    ],
                  ),
                ],
              ),
            ),          ],
          );
        },
        child: Stack(
          children: [
          // الفيديو بيملا المساحة كلها لحد شريط التحكم. قبل كده كان في
          // Center بحجم الصورة الطبيعية، فكان بيطلع شريط صغير في نص الشاشة
          // وسواد فوق وتحت، والترجمة المحروقة في الصورة كانت بتتكسر على
          // حافته.
          if (video != null)
            Positioned.fill(child: video!)
          else
          Center(
              child:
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
                              if (onOpenExternal != null) ...[
                                FilledButton(
                                  onPressed: () => onOpenExternal!(),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: SafiColors.gold,
                                    foregroundColor: SafiColors.background,
                                  ),
                                  child: const Text(
                                    'افتح بمشغّل تاني',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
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
            // إعلان قطع النت: بيظهر بس لما الاتصال يقطع فعلًا ([stalled]،
            // اللي بيتحدد من خطأ المشغّل وإعادة الاتصال)، مش مع كل تخزين
            // عادي. قبل كده كان بيظهر أثناء التخزين العادي كأن النت قطع،
            // والمستخدم طلب إنه مايظهرش غير لما يقطع بجد. وكبرناه: الشارة
            // الصغيرة كانت بتتقري كأنها تلميح مش إعلان.
            if (stalled && ready)
              Positioned(
                top: 64,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      key: const ValueKey<String>('player-offline-notice'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: SafiColors.gold.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const BusyEmoji(size: 26),
                          const SizedBox(width: 12),
                          const Text(
                            'النت قطع، بنحاول نرجّع الفيديو…',
                            style: TextStyle(
                              fontSize: 16,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                              color: SafiColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
