import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
// GlobalWidgetsLocalizations بس: الباقي بقى من material_ui و
// cupertino_ui، واستيراد flutter_localizations كله بيعمل ambiguous_import.
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

import 'format_utils.dart';
import 'models/download_settings.dart';
import 'models/models.dart';
import 'screens/admin_screen.dart';
import 'screens/browser_screen.dart';
import 'screens/bulk_download_screen.dart';
import 'screens/download_settings_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/security_settings_screen.dart';
import 'screens/vault_lock_needed_screen.dart';
import 'screens/vault_screen.dart';
import 'screens/home_screen.dart';
import 'screens/player_screen.dart';
import 'widgets/player_queue_drawer.dart';
import 'screens/settings_screen.dart';
import 'screens/transcript_screen.dart';
import 'services/bulk_download.dart';
import 'services/burn_in.dart';
import 'services/caption_overlay.dart';
import 'services/dash_manifest.dart';
import 'services/fast_sources.dart';
import 'services/app_launcher.dart';
import 'services/browser_policy.dart';
import 'services/search_window.dart';
import 'services/browser_sites.dart';
import 'services/download_options.dart';
import 'services/audio_export_message.dart';
import 'services/download_progress.dart';
import 'services/share_result.dart';
import 'services/error_mapper.dart';
import 'services/innertube.dart';
import 'services/direct_download.dart';
import 'services/queue_manager.dart';
import 'services/share_service.dart';
import 'services/shield_filter.dart';

import 'services/storage_service.dart';
import 'services/cancel_token.dart';
import 'services/storage_guard.dart';
import 'services/subtitle_cooldown.dart';
import 'services/subtitle_export.dart';
import 'services/subtitles.dart';
import 'services/transcript.dart';
import 'services/title_clean.dart';
import 'services/transcript_api.dart';
import 'services/update_route.dart';
import 'services/update_service.dart';
import 'widgets/preparing_overlay.dart';
import 'widgets/update_prompt.dart';
import 'widgets/waiting_overlay.dart';
import 'services/watch_prepare.dart';
import 'services/url_validator.dart';
import 'services/engine_errors.dart';
import 'services/play_trace.dart';
import 'services/probe_session.dart';
import 'services/stream_probe.dart';
import 'services/vault_lock.dart';
import 'services/vault_prune.dart';
import 'services/ytdlp_service.dart';
import 'services/youtube_links.dart';
import 'theme/app_theme.dart';
import 'widgets/format_sheet.dart';
import 'widgets/subtitle_label.dart';
import 'widgets/subtitle_language_list.dart';
import 'widgets/playlist_sheet.dart';

class SafiApp extends StatelessWidget {
  const SafiApp({super.key});

  /// مفتاح الجذر: اللصق/المشاركة بيقفلوا أي شاشة مفتوحة من هنا.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Safi',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const RootShell(),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  final YtdlpService _service = YtdlpService();

  /// خدمة الترجمة: أول طريقة للترجمة، والمحرك وراها.
  final TranscriptApi _transcriptApi = TranscriptApi();

  /// حارس 429 لخدمة النص: مرة واحدة في الجلسة، ومشترك بين كل التنزيلات.
  final TranscriptRateGuard _subtitleGuard = TranscriptRateGuard();

  /// InnerTube: بحث وهوية وقايمة ترجمات من غير بايثون. لو فشل، المحرك هو
  /// اللي بيكمّل زي ما كان.
  final InnerTube _innerTube = InnerTube();

  /// توكن الصفحة التانية في البحث (لو البحث جه من InnerTube).
  String? _searchContinuation;

  /// رقم البحث الحالي: أي رد لبحث أقدم بيتجاهل.
  int _searchGeneration = 0;
  final StorageService _storage = StorageService();
  final ShareService _share = ShareService();

  /// درع صافي: الفلتر مفتوح افتراضيًا، والـPIN اختياري.

  /// كولداون الترجمات: 429 من مصدر الترجمة مش «مفيش ترجمة».
  final SubtitleCooldown _subtitleCooldown = SubtitleCooldown();

  /// جسر التطبيق المساعد (درع صافي).

  /// تاب «نص فقط»: الوجهة والتوقيت واللغات، محفوظة لوحدها.

  /// فتح التطبيق من إشعار التحديث: المسار بيوصل من أندرويد، والترجمة هنا.
  final UpdateRouteChannel _updateRoute = UpdateRouteChannel();
  final UpdateNotifier _updateNotifier = UpdateNotifier();

  /// بنطلب صلاحية الإشعارات مرة واحدة في الجلسة، وأول ما يظهر تحديث فعلي.
  bool _askedForNotifications = false;
  StreamSubscription<Map<String, dynamic>>? _progressSub;

  /// آخر عتبة نسبة اتسجلت لكل عملية. السطر كان بيتكتب مع كل حدث (٤ مرات في
  /// الثانية)، والتقرير بيوصل مبتور: ٦٠٠+ سطر من نسب متكررة بتدفن اللي
  /// بيهم. بنسجّل أول بايت، وكل ١٠٪، و٩٩، و١٠٠ — وبس.
  final Map<String, int> _bytesMilestone = <String, int>{};
  Timer? _demoTimer;

  /// مؤقّت الفحص المبكر للرابط، وآخر رابط اتفحص مبكرًا.
  Timer? _prefetchTimer;
  String? _lastPrefetched;

  /// التاب الحالي كـValueNotifier: تبديل التاب بيعيد بناء الشريط والـIndexedStack
  /// بس، مش الشاشات التلاتة كلها. قبل كده كل دوسة كانت بتعيد بناء التطبيق.
  final ValueNotifier<int> _tab = ValueNotifier<int>(0);
  bool _probing = false;
  MediaInfo? _media;
  final ValueNotifier<MediaInfo?> _mediaNotifier = ValueNotifier<MediaInfo?>(
    null,
  );
  String? _error;
  String _folder = 'Download/Safi';
  SaveFolders _folders = SaveFolders.fallback;
  final List<DownloadItem> _downloads = <DownloadItem>[];

  /// الطابور: بيحدد مين يبدأ ومين يستنى، وبيرتّب اللي في الانتظار.
  /// الطابور بيشتغل بحد ثابت جوه نفسه (اتنين في نفس الوقت): مفيش إعداد
  /// للمستخدم يغيّره، والرقم عنده مش رقم في الواجهة.
  // سقف المحرك ٢ (نفس سقف مجمع المحرك في الكوتلن): كل تنزيل فيه بايثون
  // وffmpeg، وأكتر من اتنين بيخلّي النظام يقتل التطبيق على جهاز متوسط.
  late final QueueManager _queue =
      QueueManager(onStart: _startQueued, limit: 2);

  bool _wifiOnly = true;
  // إعدادات التنزيل الأربعة (شاشة مستقلة من الإعدادات).
  DownloadSettings _downloadSettings = const DownloadSettings();
  // آخر عمليات البحث: بتظهر في اقتراحات الحقل الفاضي، وبتتحفظ.
  List<String> _recentSearches = const <String>[];
  // مفتوح افتراضيًا، وبيتقرأ من الإعدادات المحفوظة بعد كده.
  bool _clipboardDetection = true;
  int _tapSeekSeconds = 0;
  // «صوت في الخلفية» محفوظ مع الإعدادات: قفل الشاشة مابيغيّروش.
  bool _backgroundAudioSetting = PlayerBackgroundPrefs.on;

  /// لغة الترجمة اللي المستخدم اختارها مرة واحدة في الإعدادات.
  String _defaultQuality = '1080p';
  EngineStatus? _engine;
  String? _lastClipboardUrl;

  /// آخر رابط مرفوض في الحافظة، عشان رسالة الرفض ماتتكررش.
  String? _lastRefusedClipboard;

  /// رابط من الحافظة معروض في بانر فوق، بدل ما يطلع تحت في سناك بار.
  String? _clipboardOffer;

  /// مشاركة وصلت والشاشة الأولى لسه ظاهرة: بتستنى لحد ما المستخدم يدوس
  /// «صليت». شاشة التنزيل مابتبانش قبل شاشة الصلاة.
  String? _pendingShared;

  /// شاشة التمويه بتظهر في كل فتح للتطبيق وفي كل رجوع من الخلفية،
  /// ما عدا أول تشغيل: أول تشغيل بيبدأ بصفحة الترحيب على طول.
  bool _veilVisible = true;

  /// الإعدادات والسجل اترجعوا من الجهاز؟ لحد ما يرجعوا بنعرض شاشة داكنة
  /// سادة، عشان مايبانش محتوى التطبيق قبل القفل في أول فتح.
  bool _ready = false;

  /// صفحة الترحيب: أول تشغيل بس، مرة واحدة في العمر، ومن غير تمويه قبلها.
  bool _welcomePending = false;

  /// بيتحرّك مع كل حدث تقدّم، عشان صفوف التنزيل الحيّة تفضل بتتحدّث.
  final ValueNotifier<int> _downloadTick = ValueNotifier<int>(0);

  /// رقم بيزيد مع كل دوسة على كارت التحديث، عشان شاشة الإعدادات تعرف
  /// تنزل لصف التحديث كل مرة (مش أول مرة بس).
  int _updateFocusToken = 0;
  bool _searching = false;
  String? _busyResultId;
  String _searchQuery = '';
  bool _searchMore = false;
  bool _searchDone = false;
  List<SearchResult> _searchResults = <SearchResult>[];
  // كام صفحة ورا بعض رجعت أقل من المطلوب. صفحة قصيرة واحدة مش دليل إن
  // القايمة خلصت (المحرك بيسقط عناصر مكسورة)، فبنستنى التانية.
  int _shortPages = 0;
  final FocusNode _searchFocus = FocusNode();
  String? _engineVersion;
  DateTime? _engineUpdatedAt;
  bool _updatingEngine = false;
  String _appVersion = '';
  UpdateCheckStatus _updateStatus = UpdateCheckStatus.idle;
  UpdateInfo? _updateInfo;
  String? _updateError;
  bool _installingUpdate = false;

  /// آخر مرة اتفحص فيها التحديث، عشان الفحص على الرجوع للتطبيق مايبقاش
  /// طلب في كل مرة.
  DateTime? _lastUpdateCheck;

  /// نسبة تنزيل التحديث (٠ لـ١) لما يكون شغّال، وnull في أي وقت تاني.
  double? _updateProgress;
  Timer? _updatePoll;
  final ApkUpdateDownloader _updateDownloader = ApkUpdateDownloader();

  /// شاشة تثبيت أندرويد بقت على وشك تظهر (أو ظهرت): بنسيب سطر فحص جوجل
  /// ظاهر للمستخدم لحد ما يرجع للتطبيق أو التحديث يخلص.
  /// فيه تثبيت مستني المستخدم (إذن أو شاشة أندرويد)؟
  bool get _installerPending =>
      _installStage == UpdateInstallStage.ready ||
      _installStage == UpdateInstallStage.permission;

  /// فحص الواقفين على 0%: التايمر بيدور كل ٥ ثواني وبيكتب سطر واحد للعنصر
  /// اللي عدّى ١٠ ثواني من غير بايت واحد. الحدث لوحده مش كفاية: لو المحرك
  /// سكت خالص مفيش حدث بيوصل، والصف بيفضل «بيبدأ» من غير أثر في التقرير.
  Timer? _stallTimer;

  /// مرحلة تثبيت التحديث: تنزيل، إذن ناقص، جاهز، أو وقف.
  UpdateInstallStage _installStage = UpdateInstallStage.idle;
  String? _installError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // قفل الخزنة: القفل التلقائي لما التطبيق يروح للخلفية فعلاً، ومسح
    // بصمات كلمة المرور وكود الاسترجاع اللي كانوا متخزنين من النسخة اللي
    // فاتت (المسار ده اتشال بالكامل).
    _vaultLock.bind(_onAutoLock);
    unawaited(_vaultLock.wipeLegacy());
    _progressSub = _service.progress.listen(_onProgress);
    // بقايا الشغل المؤقت من تشغيل سابق (مانيفست/إظهار) بتتشال في الخلفية.
    unawaited(_service.cleanupTemp());
    // تسخين المحرك (python + ffmpeg) مع فتح التطبيق: قبل كده أول تنزيل كان
    // بيقعد على 0% مستني التهيئة، وده اللي المستخدم حسّه «بيقعد كتير قبل
    // ما يبدأ يعد». الفشل بيتسكت عنه والتنزيل بيعيد التهيئة بنفسه.
    unawaited(_service.warmEngine());
    _stallTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkStalls(),
    );
    _restore();
    // المشاركة من تطبيق تاني: التطبيق ممكن يفتح بيها، أو تستقبلها وهو شغّال.
    _share.listen(_handleShared);
    _share.initialText().then((text) {
      if (text != null && text.isNotEmpty) _handleShared(text);
    });
    // إشعار «فيه إصدار جديد» بيفتح التطبيق على صف التحديث: بارد أو شغّال.
    _updateRoute.listen(_handleRoute);
    _updateRoute.initialRoute().then((route) {
      if (route != null) _handleRoute(route);
    });
    // الفحص الدوري في الخلفية (JobScheduler) بيتجدول عند كل فتح للتطبيق.
    _updateNotifier.scheduleBackgroundCheck();
    // فحص المحرك مرة واحدة عند البدء: نتيجته بتظهر في الإعدادات، وفشله
    // ما بيكسرش التطبيق.
    _service.engineCheck().then((status) {
      if (mounted) setState(() => _engine = status);
    });

    // فحص التحديث مرة واحدة عند فتح التطبيق، بنفس الفحص اللي في الإعدادات
    // (نفس الخدمة ونفس الطلب، مش فحص جديد)، عشان كارت التحديث في الرئيسية
    // يظهر لوحده من غير ما المستخدم يدوس «تحقق».
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkForUpdate();
    });
  }

  /// بترجّع السجل والإعدادات من الجهاز قبل أي حاجة تانية، عشان القائمة
  /// ماتبدأش فاضية كل مرة التطبيق يتقفل.
  Future<void> _restore() async {
    var hadSettings = true;
    try {
      final settings = await _storage.loadSettings();
      hadSettings = await _storage.hasSettings();
      final history = await _storage.loadHistory();
      final appVersion = await _service.appVersionName();
      // الترحيب بيتعرض مرة واحدة بس في العمر.
      final welcomeDone = await _storage.isWelcomeDone();
      final engineVersion = await _storage.loadEngineVersion();
      final engineUpdatedAt = await _storage.loadEngineUpdateDate();
      final downloadSettings = await _storage.loadDownloadSettings();
      final recentSearches = await _storage.loadRecentSearches();
      final folders = await _service.saveFolders();
      // مانيفستات DASH القديمة: كل فتح بيكتب واحد، ومن غير التنضيف
      // الكاش بيتملي ملفات ميتة.
      unawaited(_cleanDashManifests());
      unawaited(_refreshNetworkType(force: true));
      // تحديث صامت للمحرك: مرة كل ٣٠ يوم، ومش وقت تنزيل شغّال.
      unawaited(_maybeSilentEngineUpdate(engineUpdatedAt));
      if (!mounted) return;
      setState(() {
        _folder = settings.folder;
        _defaultQuality = settings.defaultQuality;
        _wifiOnly = settings.wifiOnly;
        _downloadSettings = downloadSettings;
        _recentSearches = recentSearches;
        _clipboardDetection = settings.clipboardDetection;
        _tapSeekSeconds = settings.tapSeekSeconds;
        PlayerSeekPrefs.seconds = settings.tapSeekSeconds;
        PlayerBackgroundPrefs.on = settings.backgroundAudio;
        _backgroundAudioSetting = settings.backgroundAudio;
        PlayerBackgroundPrefs.onChanged = (value) {
          if (!mounted) return;
          setState(() => _backgroundAudioSetting = value);
          _persistSettings();
        };
        // المشغّل بيغيّر الرقم من جوّه، والتطبيق هو اللي بيحفظه.
        PlayerSeekPrefs.onChanged = (value) {
          if (!mounted) return;
          setState(() => _tapSeekSeconds = value);
          _persistSettings();
        };
        _folders = folders;
        _appVersion = appVersion;
        _welcomePending = !welcomeDone;
        _ready = true;
        _engineVersion = engineVersion;
        _engineUpdatedAt = engineUpdatedAt;
        _downloads
          ..clear()
          ..addAll(history);
      });
    } catch (_) {
      // فشل قراءة الإعدادات من الجهاز مايقفلش التطبيق على شاشة سودة:
      // الافتراضيات بتتطبق والتطبيق بيفتح عادي.
    } finally {
      if (mounted && !_ready) setState(() => _ready = true);
    }
    // الطابور بيفضل زي ما هو بعد ما التطبيق يتقفل: اللي كان مستني بيكمّل
    // انتظاره، والمتوقف مؤقتًا بيفضل مستني المستخدم.
    _pumpQueue();
    // أول تشغيل: مجلد الحفظ بييجي من المحرك، وبعدها بنحفظه.
    if (!hadSettings) {
      final folder = await _service.defaultFolder();
      if (!mounted) return;
      setState(() => _folder = folder);
      _persistSettings();
    }
    // المحرك اللي جوه التطبيق بيكبر في العمر لوحده: يوتيوب بيسدّد طلباته
    // بعد شهور. بنحدّثه في الخلفية لو عدّى 30 يوم على آخر تحديث.
    _autoRefreshEngine();
  }

  /// تحديث صامت لمحرك التنزيل، مرة كل 30 يوم على الأقل.
  Future<void> _autoRefreshEngine() async {
    // المحرك بيتحدّث لوحده من غير APK جديد: بنسأل يوتيوب-دي-ال-بي عن آخر
    // إصدار في كل فتح، لكن مرة واحدة في اليوم بالكتير عشان مايبقاش كل فتح
    // تنزيل. لو التحديث فشل، المحرك اللي في الـAPK بيفضل شغّال زي ما هو.
    final last = _engineUpdatedAt;
    final stale = last == null || DateTime.now().difference(last).inHours >= 24;
    if (!stale || _updatingEngine) return;
    // مش بنحدّث المحرك وفيه تنزيل شغّال: التحديث بيوقف المحرك لحظة.
    if (_downloads.any((item) => item.isActive)) return;
    setState(() => _updatingEngine = true);
    final result = await _service.updateEngine();
    if (!mounted) return;
    if (!result.ok) {
      setState(() => _updatingEngine = false);
      return;
    }
    final version = result.version ?? await _service.engineVersion();
    final now = DateTime.now();
    if (!mounted) return;
    setState(() {
      _updatingEngine = false;
      _engineVersion = version;
      _engineUpdatedAt = now;
    });
    await _storage.saveEngineUpdate(at: now, version: version);
  }

  @override
  void dispose() {
    // سيرفر المانيفست المحلي بيتقفل مع الشاشة: سوكيت سايب = تسريب.
    unawaited(_dashHost.close());
    _stallTimer?.cancel();
    _prefetchTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _progressSub?.cancel();
    _demoTimer?.cancel();
    _updatePoll?.cancel();
    _downloadTick.dispose();
    super.dispose();
  }

  /// الرجوع للتطبيق من الخلفية: كشف الروابط بس (اختياري).
  ///
  /// شاشة التمويه مش بتترجع هنا: هي بتظهر في الفتح البارد بس (التطبيق
  /// بيتقفل خالص ويتفتح تاني)، والرجوع من تطبيق تاني بيسيب الشاشة زي ما هي.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkClipboard();
      // التطبيق ممكن يفضل مفتوح ساعات وفيه بناء جديد اتنشر: بنعيد الفحص
      // عند الرجوع، مرة كل ١٠ دقايق بالكتير.
      final last = _lastUpdateCheck;
      final stale =
          last == null || DateTime.now().difference(last).inMinutes >= 10;
      if (stale &&
          _updateStatus != UpdateCheckStatus.checking &&
          !_installingUpdate) {
        _checkForUpdate();
      }
    }
  }

  /// [autoOpen] = الفتح البارد: بعد شاشة الصلاة بنفتح شاشة التنزيل على
  /// الرابط اللي في الحافظة على طول، من غير سؤال ومن غير شريط «استخدم
  /// الرابط ده». الرجوع للتطبيق من الخلفية بيسيب السلوك القديم (شريط).
  Future<void> _checkClipboard({bool autoOpen = false}) async {
    void ignore(String reason) {
      if (!autoOpen) return;
      PlayTrace.instance.log(
        'CLIP_IGNORED',
        fields: <String, String>{'reason': reason},
      );
    }

    if (!_clipboardDetection) {
      ignore('disabled');
      return;
    }
    if (!mounted) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim();
      if (raw == null || raw.isEmpty) {
        ignore('empty');
        return;
      }
      // يوتيوب وغيره بيحطوا نص مع الرابط («شوف الفيديو ده: …»)، والحافظة
      // كانت بتترفض كلها لو فيها أي مسافة. بنطلّع أول رابط من النص.
      final text = firstUrlIn(raw) ?? raw;
      // الفتح التلقائي بيرد على الروابط بس: نص عادي في الحافظة بيسيب
      // الشاشة العادية زي ما هي.
      if (autoOpen &&
          UrlValidator.autoOpenTarget(enabled: _clipboardDetection, text: text) ==
              null) {
        ignore(raw == text ? 'not_a_link' : 'no_link_in_text');
        return;
      }
      if (autoOpen) {
        PlayTrace.instance.log(
          'CLIP_LINK_FOUND',
          fields: <String, String>{'host': Uri.tryParse(text)?.host ?? '-'},
        );
      }
      // في الفتح التلقائي مابنستناش التكرار: نداء «الرجوع» ممكن يكون سجّل
      // نفس الرابط قبل ما الشاشة تقفل، وساعتها كان الفتح التلقائي بيضيع.
      if (!autoOpen && text == _lastClipboardUrl) return;
      // الدرع على نص الحافظة كمان، مش الهوست بس: رابط فيه كلمة محجوبة في
      // المسار أو الاستعلام مايتحطش في الصف.
      final clipboardBlocked = shieldCheck(text).blocked;
      final problem = clipboardBlocked ? 'الرابط ده مش هيتنزّل.' : UrlValidator.problem(text);
      if (problem != null) {
        // رابط مرفوض في الحافظة: بنقوله مرة واحدة بهدوء بدل ما نعديه في صمت.
        // بنسجّله عشان مايتكررش مع كل رجوع للتطبيق.
        if (text == _lastRefusedClipboard) return;
        _lastRefusedClipboard = text;
        if (mounted) _snack(problem);
        return;
      }
      _lastClipboardUrl = text;
      if (!mounted) return;
      if (autoOpen) {
        // نفس مسار اللصق اليدوي بالظبط: نفس التحقق ونفس الفحص ونفس الشيت.
        PlayTrace.instance.log('CLIPBOARD_AUTO_OPEN');
        await _submit(text);
        return;
      }
      setState(() => _clipboardOffer = text);
    } catch (_) {
      // الحافظة مش متاحة على كل الأجهزة، وده مش خطأ.
    }
  }

  void _persistHistory() {
    _storage.saveHistory(_downloads);
  }

  void _persistSettings() {
    _storage.saveSettings(
      AppSettings(
        folder: _folder,
        defaultQuality: _defaultQuality,
        wifiOnly: _wifiOnly,
        clipboardDetection: _clipboardDetection,
        tapSeekSeconds: _tapSeekSeconds,
        backgroundAudio: _backgroundAudioSetting,
      ),
    );
  }

  /// بيحرّك الطابور خطوة: بيبدأ اللي دوره، وبعدها بيحفظ.
  /// آخر نوع شبكة عرفناه، ووقت السؤال: مش بنسأل مع كل حدث تقدّم.
  String _networkType = 'wifi';
  DateTime _networkCheckedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// بيسأل النظام نوع الشبكة (أحدث من ٥ ثواني ما بيسألش تاني).
  Future<void> _refreshNetworkType({bool force = false}) async {
    final now = DateTime.now();
    if (!force && now.difference(_networkCheckedAt).inSeconds < 5) return;
    _networkCheckedAt = now;
    final type = await _service.networkType();
    if (type == _networkType) return;
    _networkType = type;
    if (mounted) setState(() {});
    // الشبكة اتغيرت: الصفوف الممسوكة على بيانات الهاتف بتبدأ لوحدها لما
    // نبقى على Wi-Fi، واللي شغّال بيتوقف عن الاستنى.
    if (type == 'wifi') _resumeHeldForWifi();
  }

  /// كل صف ممسوك «في انتظار Wi-Fi» بيرجع للطابور.
  void _resumeHeldForWifi() {
    var resumed = 0;
    for (final item in _downloads) {
      if (!item.waitingNetwork) continue;
      item.waitingNetwork = false;
      item.message = null;
      resumed++;
    }
    if (resumed == 0) return;
    PlayTrace.instance.log('WIFI_RESUME', fields: <String, String>{'rows': '$resumed'});
    _pumpQueue();
  }

  /// تجاوز بلمسة: المستخدم قرر ينزّل على بيانات الهاتف رغم إن المفتاح مقفول.
  void _overrideMobileFor(DownloadItem item) {
    item.waitingNetwork = false;
    item.message = null;
    PlayTrace.instance.log('MOBILE_OVERRIDE', fields: <String, String>{'id': item.id});
    _pumpQueue(force: true);
  }

  void _pumpQueue({bool force = false}) {
    // بيانات الهاتف والمفتاح مقفول: الصفوف بتستنى Wi-Fi، مش بتفشل.
    final onMobile = _networkType == 'mobile' || _networkType == 'other';
    if (onMobile && !_downloadSettings.mobileDataAllowed && !force) {
      var held = 0;
      for (final item in _downloads) {
        if (!item.isQueued) continue;
        item.waitingNetwork = true;
        held++;
      }
      if (held > 0) {
        if (mounted) setState(() {});
        _persistHistory();
        return;
      }
    }
    // السقفين من إعدادات التنزيل: المباشر والمحرك. قبل كده المحرك كان
    // مثبّت على ٢ والإعداد كان بيتجاهله، فطلبه «خمسة» مكانش بيوصل لأي حاجة.
    final ceiling = concurrencyFor(
      _downloadSettings,
      onMobileData: onMobile,
    );
    _queue.directLimit = ceiling;
    _queue.limit = ceiling;
    _queue.pump(
      _downloads,
      // الصف اللي عنده رابط مباشر بيمشي على المسار السريع، والباقي محرك.
      isDirect: (item) => (item.playUrl ?? '').isNotEmpty,
    );
    if (mounted) setState(() {});
    _persistHistory();
  }

  /// صف حي (في الانتظار أو بينزل أو متوقف) لنفس الفيديو بنفس الجودة؟
  ///
  /// الطابور مابياخدش نفس التنزيل مرتين: الدوسة المكررة على «تنزيل» أو
  /// اختيار نفس النتيجة مرتين كان بيضيف صفين لنفس الملف. المفتاح هو نفسه
  /// مفتاح كاش الفحص (`yt:<id>` أو الرابط زي ما هو)، والجودة جزء من
  /// المقارنة عشان تنزيل 1080p و720p لنفس الفيديو يبقوا صفين بحق.
  ///
  /// [qualityKey] هو مفتاح الجودة (`bulkQualityKey`/`bulkRowQualityKey`):
  /// `formatId` لو موجود، وإلا الطول أو صيغة الصوت. قبل كده المقارنة كانت
  /// على `formatId` الفاضي، وكل الصفوف بلا `formatId` كانت بتتحسب نسخة من
  /// بعض — يعني 720p كان بيتخطى لأنه «موجود» بعد ما 1080p دخل الطابور.
  DownloadItem? _liveDuplicate(String? url, String? qualityKey) {
    final key = probeCacheKey(url ?? '');
    if (key.isEmpty || key == 'url:') return null;
    final wanted = qualityKey ?? '';
    for (final item in _downloads) {
      final live = item.phase == DownloadPhase.queued ||
          item.phase == DownloadPhase.running ||
          item.phase == DownloadPhase.paused;
      if (!live) continue;
      if (probeCacheKey(item.url ?? '') != key) continue;
      if (bulkRowQualityKey(item) != wanted) continue;
      return item;
    }
    return null;
  }

  /// عنصر شغّال وواقف على 0% من غير بايت واحد؟ سطر واحد في التقرير بيقول
  /// الوقت اللي عدّى والمرحلة، عشان نعرف الوقت بيروح فين فعلًا.
  void _checkStalls() {
    if (!mounted) return;
    final now = DateTime.now();
    for (final item in _downloads) {
      if (item.phase != DownloadPhase.running) continue;
      if (item.stallLogged) continue;
      if (item.percent > 0 || item.speedBytesPerSecond != null) continue;
      final since = item.runningSince ?? item.tappedAt;
      if (since == null) continue;
      final elapsed = now.difference(since).inMilliseconds;
      if (elapsed < 10000) continue;
      item.stallLogged = true;
      PlayTrace.instance.log(
        'DOWNLOAD_STALL',
        fields: <String, String>{
          'job': item.id,
          'elapsed_ms': '$elapsed',
          'stage': item.stage.isEmpty
              ? (item.ackMs == null ? 'engine_start' : 'extract')
              : item.stage,
          'percent': item.percent.toStringAsFixed(1),
          'bytes': item.downloadedBytes?.toString() ?? '-',
          'ack_ms': item.ackMs?.toString() ?? '-',
          'last': item.lastLine.isEmpty ? '-' : item.lastLine,
        },
      );
    }
  }

  /// ترتيب العرض: الشغّال الأول، وبعده اللي في الانتظار بترتيب الطابور،
  /// وبعده المتوقف مؤقتًا، وفي الآخر اللي خلص (الأحدث فوق).
  List<DownloadItem> get _sortedDownloads {
    final live = <DownloadItem>[];
    final finished = <DownloadItem>[];
    for (final item in _downloads) {
      // اللي في الخزنة مش بيظهر في المكتبة العادية: دي كل فكرة الخزنة.
      if (item.inVault) continue;
      if (item.isLive) {
        live.add(item);
      } else {
        finished.add(item);
      }
    }
    int rank(DownloadItem item) => item.isActive ? 0 : (item.isQueued ? 1 : 2);
    live.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return _downloads.indexOf(a).compareTo(_downloads.indexOf(b));
    });
    finished.sort(
      (a, b) => _downloads.indexOf(b).compareTo(_downloads.indexOf(a)),
    );
    return <DownloadItem>[...live, ...finished];
  }

  /// تحريك عنصر في الطابور خطوة لفوق أو لتحت.
  void _moveQueued(DownloadItem item, int delta) {
    if (!_queue.move(_downloads, item, delta)) return;
    setState(() {});
    _persistHistory();
  }

  /// بيتنادى من الطابور لما عنصر يبقى دوره. العنصر بيكون بقى `running`.
  ///
  /// لو العنصر ليه مجلد تنزيل مؤقت من محاولة قبل كده، بنكمّل منه بـ
  /// `--continue` بدل ما نبدأ من الأول.
  void _startQueued(DownloadItem item) {
    // قد إيه قعد في الطابور قبل ما يبدأ: بيقول لو التأخير من الزحمة ولا
    // من الشبكة، بدل ما كل تأخير يتحسب «المحرك بطيء».
    final queuedAt = item.tappedAt;
    if (queuedAt != null) {
      PlayTrace.instance.log(
        'QUEUE_WAIT',
        fields: <String, String>{
          'job': item.id,
          'ms': '${DateTime.now().difference(queuedAt).inMilliseconds}',
        },
      );
    }
    // المحرك لسه مابدأش: الصف بيقول «بيبدأ» لحد أول حدث تقدّم حقيقي.
    item.starting = true;
    // الساعة بتبدأ من هنا مش من الدوسة: صف مستني دوره ربع ساعة في الطابور
    // مايتحسبش «واقف على 0%» وهو لسه مابدأش.
    item.runningSince = DateTime.now();
    item.tappedAt ??= item.runningSince;
    item.stallLogged = false;
    item.downloadedBytes = null;
    item.stage = '';
    _run(item, _optionFor(item), resume: item.stagingKey != null);
  }

  /// خيار الجودة لعنصر محفوظ: بنعيد بناءه من الحقول اللي في السجل، عشان
  /// الطابور وإعادة المحاولة يشتغلوا بعد إعادة التشغيل.
  FormatOption _optionFor(DownloadItem item) => FormatOption(
    id: item.formatId ?? item.height?.toString() ?? '',
    label: item.label,
    sub: '',
    kind: item.kind ?? FormatKind.video,
    sizeBytes: item.expectedBytes,
    height: item.height,
    formatId: item.formatId,
    audioFormat: item.audioFormat,
    audioQuality: item.audioQuality,
  );

  /// نتيجة الترجمة بعد ما الفيديو يخلص.
  ///
  /// الترتيب: جوّه الفيديو (لو المستخدم اختار كده والدمج نجح) → ملف المحرك →
  /// رابط الترجمة اللي جه مع الرد (InnerTube أو المحرك) → خدمة الترجمة
  /// الخارجية. وكل فشل بيتقال للمستخدم بجملة واحدة مفهومة، والتفاصيل
  /// التقنية بتتسجل في تقرير الأدمن.
  /// بعد التنزيل: قص المقطع لو مطلوب، وبعدها الترجمة.
  Future<void> _finishAfterDownload(
    DownloadItem item,
    Map<String, dynamic> event,
  ) async {
    await _applyTrim(item);
    if (!mounted) return;
    await _finishSubtitle(item, event);
  }

  /// قص المقطع على ffmpeg المحلي.
  ///
  /// **السبب:** القص كان بيتبعت للمحرك كـ`--download-sections` بس. مسار
  /// InnerTube المدموج (`_runMerged`) ومسار التنزيل السريع
  /// (`_runFastDownload`) ماكانوش بيقروا `extras` خالص، فالمقطع كان بيتقص
  /// في مسار yt-dlp وبيتجاهل في التانيين. دلوقتي القص خطوة واحدة بعد أي
  /// تنزيل، وبتتخطى بس لما المحرك نفسه يكون قص.
  Future<void> _applyTrim(DownloadItem item) async {
    if (!item.hasTrim || item.trimDoneInPost || item.trimming) return;
    final video = item.savedPath;
    if (video == null || video.isEmpty) return;
    // المحرك قال إنه خد الأقسام، بس مسار التنزيل السريع والمسار المدموج
    // مابيقراوش extras خالص — فالمقطع كان بينزل كامل والقص بيتخطى. بنقيس
    // الملف على القرص: لو طوله هو المطلوب يبقى اتقص فعلًا، وإلا بنقص هنا.
    if (item.trimByEngine) {
      // عناصر قديمة محفوظة قبل ما القص يتحول لمحلي. التسامح بقى واحد
      // بالظبط: تانيتين على مقطع دقيقة كان ممكن يتخطى القص كله، والمدة
      // لوحدها مابتفرّقش بين 00:00-01:00 و01:00-02:00.
      final target = (item.trimEnd! - item.trimStart!).toDouble();
      final actual = await _service.fileDurationSeconds(video);
      // قياس فاشل أو صفر مش دليل إن القص حصل: بنقص هنا.
      if (actual != null && actual > 0 && (actual - target).abs() <= 1) return;
    }
    item.trimming = true;
    item.postStage = PostStage.trim.name;
    if (mounted) setState(() {});
    final started = DateTime.now();
    var err = '-';
    var detail = '-';
    var mode = '-';
    Map<String, String>? result;
    try {
      result = await _service.trimVideo(
        videoPath: video,
        startSeconds: item.trimStart!,
        endSeconds: item.trimEnd!,
        jobId: item.id,
        // لو في ترجمة مختارة، الكيوات هتتزح على وقت البداية المطلوب، فالنسخ
        // اللي بيبدأ من keyframe قبله كان بيخلّي الترجمة بدري ثانية أو اتنين.
        // القص الدقيق بيشيل الفرق من أصله.
        // القص الدقيق مطلوب بس لما يكون فيه ملف ترجمة فعلًا هيتظهر. لو
        // الترجمة اتطلبت وفشلت (saved=0)، مفيش حاجة تتظهر، والنسخ بلا
        // إعادة ترميز أسرع وأدق.
        accurate: item.subtitle != null && item.subtitleOnDisk,
      );
      if (result == null) {
        err = 'no_result';
      } else {
        mode = result['mode'] ?? '-';
        if (result['ok'] != '1') {
          err = (result['err'] ?? '').isEmpty ? 'failed' : result['err']!;
          detail = result['detail'] ?? '-';
        }
      }
    } catch (error) {
      err = 'exception';
      detail = '$error';
    }
    item.trimming = false;
    item.postStage = '';
    item.postPercent = null;
    final ok = result != null && result['ok'] == '1';
    PlayTrace.instance.log(
      'TRIM_RESULT',
      fields: <String, String>{
        'ok': ok ? '1' : '0',
        'start': '${item.trimStart}',
        'end': '${item.trimEnd}',
        'target': '${item.trimEnd! - item.trimStart!}',
        'dur_in': result?['durIn'] ?? '-',
        'dur_out': result?['durOut'] ?? '-',
        'mode': mode,
        'ms': '${DateTime.now().difference(started).inMilliseconds}',
        'err': err,
        'replaced': result?['replaced'] ?? '-',
        'detail': _redact(detail),
      },
    );
    if (!mounted) return;
    final newPath = result?['videoPath'] ?? '';
    if (ok && newPath.isNotEmpty) {
      item.trimDoneInPost = true;
      setState(() => item.savedPath = newPath);
      _persistHistory();
      // المدة بعد القص هي مدة المقطع. الرقم القديم كان بيفضل مدة الفيديو
      // الكامل، فالصف بيقول رقم مش بتاعه.
      // الحجم كمان بيتغير مع القص، والصف كان بيفضل يقول حجم الفيديو
      // الكامل. المدة والحجم من الملف الجديد نفسه.
      // الحقيقة على الشاشة: المقطع بقى هو الفيديو، والأصل اتشال ولا لسه.
      final replaced = result['replaced'] == '1';
      _snack(
        replaced
            ? 'اتقص الفيديو، والملف الكامل اتشال.'
            : 'اتقص الفيديو، بس الملف الكامل لسه موجود — شيله بنفسك لو مش محتاجه.',
      );
      // الصورة من الملف الجديد: الصف كان بيوري أول فريم الفيديو الكامل.
      unawaited(_service.videoThumbnail(newPath).then((thumb) {
        if (!mounted || thumb == null || thumb.isEmpty) return;
        setState(() => item.thumbPath = thumb);
        _persistHistory();
      }));
      unawaited(_service.fileDurationSeconds(newPath).then((seconds) {
        if (!mounted) return;
        var size = item.expectedBytes;
        try {
          size = File(newPath).lengthSync();
        } catch (_) {
          // الملف اتقري خلاص فوق: فشل قراءة الحجم مش فشل للقص.
        }
        setState(() {
          if (seconds != null && seconds > 0) item.durationSeconds = seconds;
          item.expectedBytes = size;
        });
        _persistHistory();
      }));
      return;
    }
    setState(() {});
    // القص فشل: الملف الكامل موجود، فمابنضيّعوش. بنقولها في سطر واحد.
    _snack('القص ماحصلش، والفيديو نزل كامل.');
  }

  /// حفظ الترجمة كملف PDF في التنزيلات.
  ///
  /// المصدر ملف الترجمة المحفوظ مع العنصر. لو مفيش ملف، مفيش محاولة ومفيش
  /// رسالة عامة: السطر بيقول إن مفيش ترجمة محفوظة. النص العادي مش ملف:
  /// بيتقري ويتنسخ من شاشة النص والترجمة.
  Future<void> _exportSubtitlePdf(DownloadItem item, {bool openFolder = false}) async {
    // الملف موجود من مرة قبل كده؟ بنفتح مجلده على طول. مفيش إعادة كتابة
    // ملف هو موجود أصلًا، ومفيش رسالة «اتحفظ» على حاجة اتحفظت من زمان.
    final known = (item.pdfName ?? '').trim();
    if (openFolder && known.isNotEmpty) {
      final there = await _service.fileExists('Movies/Safi/ترجمات/$known');
      if (there == true) {
        await _openTranscriptsFolder();
        return;
      }
    }
    final title = displayTitle(item.title);
    final baseMeta = exportMetaLines(
      duration: (item.durationSeconds ?? 0) > 0
          ? formatDuration(item.durationSeconds!)
          : null,
      url: item.url,
    );
    // المصدر الأول: ملف النص الكامل اللي فيه القسمين (الأصلي + العربي).
    // من غير كده: ملف الترجمة الجانبي، زي الأول بالظبط.
    List<Cue> original = const <Cue>[];
    List<Cue> translated = const <Cue>[];
    var originalLabel = '';
    final transcript = await _transcriptFor(item);
    if (transcript != null) {
      original = transcript.original;
      translated = transcript.arabic;
      originalLabel = transcript.originalLabel;
    }
    if (original.isEmpty) {
      final path = item.subtitlePath;
      if (path != null && File(path).existsSync()) {
        try {
          original = parseCues(await File(path).readAsString());
        } catch (_) {
          original = const <Cue>[];
        }
      }
    }
    if (original.isEmpty && translated.isEmpty) {
      _snack('لا توجد ترجمة محفوظة مع هذا الفيديو.');
      return;
    }
    var saved = 0;
    var lastName = '';
    if (original.isNotEmpty) {
      final result = await exportSubtitleDocument(
        title: title,
        cues: original,
        meta: <String>[
          ...baseMeta,
          if (originalLabel.trim().isNotEmpty) originalLabel.trim(),
        ],
      );
      if (result.ok) {
        saved++;
        lastName = result.name;
      }
    }
    // الترجمة لو موجودة: ملف تاني بلغتها، مش نفس الملف بعنوانين.
    if (translated.isNotEmpty && translated.length != original.length) {
      final result = await exportSubtitleDocument(
        title: '$title — مترجم',
        cues: translated,
        meta: <String>[...baseMeta, 'اللغة: عربي'],
      );
      if (result.ok) saved++;
    }
    if (!mounted) return;
    if (saved == 0) {
      _snack('تعذّر حفظ الملف.');
      return;
    }
    // اسم الملف بيتحفظ على العنصر: المرة الجاية الزرار بيفتح المجلد بدل ما
    // يعمل نسخة تانية.
    if (lastName.isNotEmpty) {
      item.pdfName = lastName;
      _persistHistory();
    }
    _snack(
      saved == 1
          ? 'تم حفظ ملف PDF في مجلد صافي: Movies/Safi/ترجمات'
          : 'تم حفظ ملفين PDF (الأصلي والمترجم) في مجلد صافي: Movies/Safi/ترجمات',
    );
    // الرسالة تبقى تأكيد ثانوي: الشغل الأساسي إن المجلد يتفتح قدامه.
    if (openFolder) await _openTranscriptsFolder();
  }

  /// تحويل فيديو نزل خلاص لملف صوت.
  ///
  /// بيستخدم نفس مسار الصوت في المحرك (ffmpeg) اللي بيستخدمه التنزيل،
  /// فالمكتبات المطلوبة متجرّبة أصلًا. الفيديو الأصلي مايتلمسش.
  Future<void> _convertToAudio(DownloadItem item) async {
    final path = item.savedPath;
    if (path == null || !File(path).existsSync()) {
      _snack('الملف مش موجود على الجهاز.');
      return;
    }
    if (item.isAudio) {
      _snack('العنصر ده صوت أصلًا.');
      return;
    }
    _snack('بحوّل الصوت…');
    final result = await _service.extractAudio(
      videoPath: path,
      name: displayTitle(item.title),
    );
    if (!mounted) return;
    if (result == null || result['ok'] != '1' || (result['path'] ?? '').isEmpty) {
      final detail = (result?['err'] ?? '').trim();
      // الفشل بيتسجل كمان: قبل كده كان AUDIO_EXPORT بيتكتب على النجاح بس،
      // فالتقرير كان بيوري ok=1 مرة ويسكت عن كل مرة فشلت.
      PlayTrace.instance.log(
        'AUDIO_EXPORT',
        fields: <String, String>{
          'ok': '0',
          'from': 'video',
          'err': _redact(detail.isEmpty ? 'no_result' : detail),
        },
      );
      _snack(audioExportMessage(detail, (result?['detail'] ?? '').trim()));
      return;
    }
    PlayTrace.instance.log(
      'AUDIO_EXPORT',
      fields: <String, String>{'ok': '1', 'from': 'video'},
    );
    _snack('الصوت اتحفظ في مجلد الموسيقى.');
  }

  /// قفل الخزنة: قفل شاشة الهاتف أو البصمة، ونقل الملفات.
  final VaultLock _vaultLock = VaultLock();

  /// رجوع ملف من الخزنة شغّال دلوقتي: التنضيف بيستنى، لأن الملف بيتنقل
  /// وقتها ووجوده مش مستقر.
  bool _restoring = false;

  /// فتح الخزنة: قفل الشاشة أو البصمة.
  ///
  /// لو الجهاز مالوش قفل، الخزنة ماتفتحش مفتوحة: بنشرحله وبنوديه إعدادات
  /// الأمان في الهاتف. لو عدّى القفل، بنفتح المكتبة.
  Future<void> _openVault() async {
    // الخزنة كانت بتفشل على جهاز المستخدم من غير أي أثر. كل خطوة بقى ليها
    // سطر في التقرير: الدوسة، سؤال قفل الجهاز، نافذة القفل، وفتح الشاشة.
    // من غير السطور دي أي إصلاح تاني بيبقى تخمين.
    PlayTrace.instance.log('VAULT_TAP');
    try {
      final secure = await _vaultLock.deviceSecure();
      PlayTrace.instance.log(
        'VAULT_DEVICE_SECURE',
        fields: <String, String>{'value': secure == null ? 'unknown' : (secure ? '1' : '0')},
      );
      if (!mounted) return;
      if (secure == null) {
        // الجسر ماردّش: مش معنى إن الجهاز مالوش قفل، فمابنوديهوش شاشة
        // «فعّل قفل الشاشة» على الفاضي.
        _snack('مش قادر أسأل قفل الجهاز. جرّب تاني.');
        return;
      }
      if (!secure) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => VaultLockNeededScreen(lock: _vaultLock),
          ),
        );
        return;
      }
      final started = DateTime.now();
      final unlocked = await _vaultLock.unlock();
      PlayTrace.instance.log(
        'VAULT_UNLOCK',
        fields: <String, String>{
          'ok': unlocked ? '1' : '0',
          'ms': '${DateTime.now().difference(started).inMilliseconds}',
        },
      );
      if (!mounted) return;
      if (!unlocked) {
        _snack('الخزنة مافتحتش. دوس تاني وجرّب البصمة أو قفل الشاشة.');
        return;
      }
      // التنضيف مابيمنعش الفتح: كان بيتنادى قبله، ولو وقع مكنش فيه خزنة.
      unawaited(_pruneMissingVaultItems());
      await _showVault();
      PlayTrace.instance.log(
        'VAULT_OPEN',
        fields: <String, String>{
          'items': '${_downloads.where((item) => item.inVault).length}',
        },
      );
    } catch (error) {
      PlayTrace.instance.log(
        'VAULT_ERROR',
        fields: <String, String>{'err': redactText('$error', limit: 120)},
      );
      if (mounted) _snack('الخزنة مافتحتش. جرّب تاني.');
    }
  }

  /// تنضيف الخزنة من صفوف ملفاتها مش موجودة.
  ///
  /// بعد استرجاع النسخة على تليفون جديد، السجل بيرجع والملفات لأ، فالصفوف
  /// بتفضل على الشاشة من غير حاجة وراها. الفحص بيحصل قبل أي حذف، والسجل
  /// مايتلمسش غير لما الفحص يقول إن الملف مش موجود. لو فيه رجوع شغّال،
  /// التنضيف بيتخطى الجولة دي.
  Future<void> _pruneMissingVaultItems() async {
    if (_restoring) return;
    // الفحص عبر الجانب الأصلي: File(path).exists() بيرجّع false لـ
    // content:// وللمسار النسبي، فملف خزنة سليم كان بيتعلّم «مش موجود».
    // والفحص اللي مش قادر يتأكد بيرجّع true، فالصف بيفضل.
    final gone = await missingVaultItems(
      _downloads,
      exists: (path) async {
        final there = await _service.fileExists(path);
        return there ?? true;
      },
    );
    // رجوع بدأ وإحنا بنفحص: بنسيب الجولة دي كلها.
    if (_restoring || !mounted || gone.isEmpty) return;
    // مش بنحذف من السجل: بنعلّم الصف إن ملفه مش موجود. الحذف كان بيمسح
    // أثر ملف حقيقي لو الفحص غلط، والمستخدم هو اللي يقرر.
    setState(() {
      for (final item in gone) {
        item.missingOnDevice = true;
      }
    });
    _persistHistory();
    for (final item in gone) {
      PlayTrace.instance.log(
        'VAULT_PRUNE',
        fields: <String, String>{
          'action': 'mark_missing',
          'id': item.id,
          // المسار اللي اتحقق منه بالحرف: من غيره التقرير مش بيقول إحنا
          // دورنا فين.
          'path': _redact(item.savedPath ?? '-'),
        },
      );
    }
    _snack(
      gone.length == 1
          ? 'ملف في الخزنة مش موجود على الجهاز. الصف فضل مكانه ومعلّم.'
          : '${gone.length} ملفات في الخزنة مش موجودة على الجهاز. الصفوف فضلت '
              'مكانها ومعلّمة.',
    );
  }

  /// التطبيق راح للخلفية فعلاً: الخزنة تتقفل على طول.
  ///
  /// بنقفل كل اللي فوق الرئيسية (الخزنة، والمشغّل اللي اتفتح منها)، وبعدها
  /// بنشيل منع لقط الشاشة. الشاشات اللي بنفتحها إحنا (قفل الشاشة، منتقي
  /// مجلد، شاشة تثبيت) مش بتوصل هنا، لأن الجسر بيعلم عليها قبل ما تفتح.
  void _onAutoLock() {
    if (!mounted) return;
    SafiApp.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    unawaited(_vaultLock.setSecure(false));
  }

  Future<void> _showVault() async {
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => VaultScreen(
          lock: _vaultLock,
          items: _downloads.where((item) => item.inVault).toList(),
          onOpen: (item) => unawaited(_openItem(item, fromVault: true)),
          onShare: _shareItem,
          onRestore: (item) => unawaited(_restoreFromVault(item)),
          onDelete: (item) => unawaited(_deleteFromVault(item)),
          // إعدادات الأمان بتتفتح من هنا بس: الشاشة دي مش بتظهر غير بعد
          // ما قفل الخزنة يتفتح.
          onSecuritySettings: () => unawaited(_openSecuritySettings()),
          // إعدادات الأمان بتتفتح من هنا بس، والشاشة دي مش بتظهر غير بعد
          // ما قفل الخزنة يتفتح.
          ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openSecuritySettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const SecuritySettingsScreen(),
      ),
    );
    if (mounted) setState(() {});
  }

  /// «التعديل في الخزنة»: الملف بيتنقل لمساحة التطبيق الخاصة وبيتشال من
  /// الجاليري والتنزيلات، والعنصر بيختفي من المكتبة العادية.
  Future<void> _moveToVault(DownloadItem item) async {
    final path = item.savedPath;
    if (path == null || path.isEmpty) {
      _snack('الملف مش موجود على الجهاز.');
      return;
    }
    final result = await _service.vaultMove(path: path, isAudio: item.isAudio);
    if (!mounted) return;
    if (result == null || result['ok'] != '1') {
      final why = (result?['err'] ?? '').trim();
      if (why == 'busy_trim') {
        _snack('الملف بيتقص دلوقتي. استنى القص يخلص وبعدين انقله للخزنة.');
        return;
      }
      _snack(why.isEmpty ? 'تعذّر نقل الملف للخزنة.' : 'تعذّر نقل الملف للخزنة: $why');
      return;
    }
    setState(() {
      item.inVault = true;
      item.savedPath = result['path'];
    });
    _persistHistory();
    PlayTrace.instance.log(
      'VAULT_MOVE',
      fields: <String, String>{'ok': '1', 'deleted': result['deleted'] ?? '-'},
    );
    _snack('الملف بقى في الخزنة، ومش هيظهر في الجاليري ولا التنزيلات.');
  }

  /// رجوع الملف من الخزنة للمكتبة والجاليري.
  Future<void> _restoreFromVault(DownloadItem item) async {
    final path = item.savedPath;
    if (path == null || path.isEmpty) {
      _snack('الملف مش موجود.');
      return;
    }
    _restoring = true;
    Map<String, String>? result;
    try {
      result = await _service.vaultRestore(path: path, isAudio: item.isAudio);
    } finally {
      _restoring = false;
    }
    if (!mounted) return;
    if (result == null || result['ok'] != '1' || (result['path'] ?? '').isEmpty) {
      final why = (result?['err'] ?? '').trim();
      // الملف بيفضل في الخزنة لو النشر مارجّعش مرجع مقروء: بنقول السبب
      // بدل «تعذّر» العامة، والمستخدم يعرف إن حاجته لسه مكانها.
      _snack(
        why == 'unverified_restore'
            ? 'الملف اتنشر بس مش مقروء. سايبه في الخزنة لحد ما نحل السبب.'
            : 'تعذّر رجوع الملف للمكتبة.',
      );
      return;
    }
    setState(() {
      item.inVault = false;
      item.savedPath = result!['path'];
    });
    _persistHistory();
    _snack('الملف رجع للمكتبة والجاليري.');
  }

  /// حذف نهائي من داخل الخزنة.
  Future<void> _deleteFromVault(DownloadItem item) async {
    final path = item.savedPath;
    if (path != null && path.isNotEmpty) {
      try {
        final file = File(path);
        if (file.existsSync()) file.deleteSync();
      } catch (_) {
        // الحذف فشل: العنصر بيفضل في القائمة، والمستخدم بيشوف إنه لسه فيه.
      }
    }
    setState(() {
      _downloads.removeWhere((other) => other.id == item.id);
    });
    _persistHistory();
    _snack('اتحذف من الجهاز.');
  }

  /// كيوات الترجمة مضبوطة على المقطع: المقطع بيبدأ من ٠.
  List<Cue> _clipCues(DownloadItem item, List<Cue> cues) {
    if (!item.hasTrim) return cues;
    if (item.trimByEngine && !item.trimDoneInPost) return cues;
    return shiftCuesToClip(
      cues,
      start: item.trimStart!,
      length: item.trimEnd! - item.trimStart!,
    );
  }

  Future<void> _finishSubtitle(
    DownloadItem item,
    Map<String, dynamic> event,
  ) async {
    // العنصر الواحد بيعمل الترجمة مرة واحدة: جلب واحد، حفظ واحد، وإظهار أو
    // ملف واحد. قبل كده الحدث كان بيوصل مرتين (مسار المحرك ومسار الدمج)
    // فالسطور كلها كانت بتتكرر مرتين في التقرير.
    if (item.subtitleDone) return;
    item.subtitleDone = true;
    final track = item.subtitle;
    // سطر واحد بيقول إن دالة الترجمة اشتغلت أصلًا وبأي تركة: قبل كده كان
    // سكوتها ممكن يكون «ماتنادتش» أو «رجعت بدري»، ومفيش حاجة بتفرّق.
    PlayTrace.instance.log(
      'SUBTITLE_FETCH_BEGIN',
      fields: <String, String>{
        'track': track?.code ?? 'none',
        'target': track?.translateTo ?? '',
        'saved': item.subtitlePath == null ? '0' : '1',
      },
    );
    if (track == null || item.subtitlePath != null || item.subtitleEmbedded) {
      return;
    }

    // ٠) اتحطت جوّه الفيديو في نفس التنزيل: خلصنا.
    if (event['subtitleEmbedded'] == true) {
      if (!mounted) return;
      setState(() {
        item.subtitleEmbedded = true;
        item.subtitlePath = item.savedPath;
      });
      _persistHistory();
      return;
    }

    final enginePath = event['subtitlePath'] as String?;
    final outcome = event['subtitleOutcome'] as String? ?? 'none';

    // ١) المحرك: هو اللي نزّل الفيديو، فملف الترجمة اللي كتبه جنبه هو
    // الأول — أسرع ومش محتاج شبكة تانية.
    if (enginePath != null && enginePath.isNotEmpty) {
      // المحرك بيقول إنه كتب الملف: بنتأكد إنه على القرص فعلًا. طلب ترجمة
      // اتحدد على 429 بيرجّع مسار من غير ملف، والصف كان بيقول «معاها».
      final onDisk = await File(enginePath).exists();
      if (onDisk) {
        if (!mounted) return;
        setState(() => item.subtitlePath = enginePath);
        _persistHistory();
        return;
      }
    }
    if (outcome == 'move_failed') {
      if (mounted) _snack('الترجمة اتنزلت بس ماقدرتش أحطها جنب الفيديو.');
      return;
    }

    // ٢) خدمة النص الأول، مش الآخر: timedtext بيرد 429 على نفس الـIP اللي
    // اتحدد، فكل محاولة عليه بتاكل الحد المسموح من غير ما تجيب حرف. المسار
    // ده بيشتغل فعلًا على جهازه، فبيبقى هو الأول.
    final fallbackTrace = DiscoveryTrace.instance;
    fallbackTrace.begin(
      'subtitle',
      videoHash: PlayTrace.hashVideo(item.url ?? _lastUrl),
      source: 'third_party',
    );
    fallbackTrace.log(
      'subtitle',
      'SUBTITLE_FALLBACK_BEGIN',
      fields: <String, String>{'source': 'transcript_api', 'lang': track.code},
    );
    // حارس 429: التركة اللي ردّت «حد من الطلبات» مابنضربهاش تاني في نفس
    // الجلسة، وبعد أي 429 بنستنى شوية بدل ما نكرر فورًا.
    final guardKey = '${item.videoId ?? item.url ?? _lastUrl}:${track.code}';
    if (!_subtitleGuard.allow(guardKey)) {
      fallbackTrace.log(
        'subtitle',
        'SUBTITLE_FALLBACK_SKIP',
        fields: <String, String>{
          'reason': _subtitleGuard.isDead(guardKey) ? 'rate_limited_before' : 'cooling',
          'lang': track.code,
        },
      );
      return;
    }
    final fetched = await _transcriptApi.vtt(
      item.url ?? _lastUrl,
      lang: track.code,
    );
    if (fetched.failure == TranscriptFailure.rateLimited) {
      _subtitleGuard.noteRateLimited(guardKey);
    } else if (fetched.status == TranscriptStatus.ok) {
      _subtitleGuard.noteSuccess();
    }
    fallbackTrace.log(
      'subtitle',
      'SUBTITLE_FALLBACK_END',
      fields: <String, String>{
        'status': fetched.status.name,
        'bytes': '${fetched.vtt?.length ?? 0}',
      },
    );
    if (fetched.status == TranscriptStatus.ok && fetched.vtt != null) {
      final sourceCues = parseCues(fetched.vtt!);
      final target = (track.translateTo ?? '').trim();
      // الترجمة الحقيقية: نفس الفيديو بلغة الهدف من نفس الخدمة. التوقيتات
      // بتاخد من المصدر زي ما هي والنص المترجم بس، عشان الترجمة الآلية
      // أحيانًا بتقسّم السطور بشكل مختلف.
      if (target.isNotEmpty &&
          target.toLowerCase() != track.code.toLowerCase() &&
          sourceCues.isNotEmpty) {
        // خدمة النص مابتترجمش: طلب لغة مش موجودة بيرجّع نفس نص المصدر
        // بنفس التوقيتات. الترجمة بتحصل هنا، والترتيب: Google الأول وبعده
        // MyMemory، واللي يرجّع عربي فعلي هو اللي بيتحسب.
        final translateStart = DateTime.now();
        ({List<String> texts, String provider})? result;
        try {
          // سقف ٢٠ ثانية للمرحلة كلها: الترجمة الزايدة على كده بتخلي
          // المستخدم مستني ملف ترجمة مش فيلم.
          result = await _translateCues(
            sourceCues,
            target,
            track.code,
          ).timeout(const Duration(seconds: 20));
        } on TimeoutException {
          result = null;
        }
        final translateMs = DateTime.now()
            .difference(translateStart)
            .inMilliseconds;
        final real = result != null && _looksLikeTarget(target, result.texts);
        fallbackTrace.log(
          'subtitle',
          'SUBTITLE_TRANSLATE_END',
          fields: <String, String>{
            'target': target,
            'provider': result?.provider ?? 'none',
            'source_cues': '${sourceCues.length}',
            'ms': '$translateMs',
            'real': real ? '1' : '0',
          },
        );
        if (real) {
          final merged = <Cue>[
            for (var i = 0; i < sourceCues.length; i++)
              Cue(
                start: sourceCues[i].start,
                end: sourceCues[i].end,
                text: result.texts[i],
              ),
          ];
          final savedTarget = await _writeSubtitleCues(
            item,
            merged,
            SubtitleTrack(
              code: target,
              name: track.name,
              auto: track.auto,
              url: track.url,
            ),
          );
          _lastSubtitleProvider = result.provider;
          if (savedTarget) {
            if (item.hardSubtitle) {
              if (!await _burnSubtitles(item, merged, target)) {
                await _embedSidecarIntoVideo(item, target);
                _burnFellBack(item);
              }
            } else {
              await _embedSidecarIntoVideo(item, target);
            }
            await _saveTranscript(
              item,
              arabic: merged,
              original: sourceCues,
              originalLabel: languageLabelFor(track.code),
            );
            if (!mounted) return;
            return;
          }
          if (!mounted) return;
        }
      }
      // مفيش ترجمة حقيقية: الملف بياخد لغة المصدر اللي جبناها فعلًا، مش
      // اللغة المطلوبة — اسم ملف بيقول ar ونصه إنجليزي أسوأ من مفيش ملف.
      final actual = SubtitleTrack(
        code: track.code,
        name: track.name,
        auto: track.auto,
        url: track.url,
        filePath: track.filePath,
      );
      final saved = await _writeSubtitleCues(item, sourceCues, actual);
      if (saved) {
        _lastSubtitleProvider = 'none';
        if (item.hardSubtitle) {
          if (!await _burnSubtitles(item, sourceCues, track.code)) {
            await _embedSidecarIntoVideo(item, track.code);
            _burnFellBack(item);
          }
        } else {
          await _embedSidecarIntoVideo(item, track.code);
        }
        await _saveTranscript(
          item,
          original: sourceCues,
          originalLabel: languageLabelFor(track.code),
        );
        if (!mounted) return;
        return;
      }
      if (!mounted) return;
      _snack('الترجمة اتنزلت بس ماقدرتش أحطها جنب الفيديو.');
      return;
    }

    // ٣) رابط الترجمة اللي جه مع الرد: احتياطي لما خدمة النص ترفض.
    // لو الرابط انتهى (403/410/فاضي) بنجيب واحد جديد من الفحص مرة واحدة.
    if (await _saveSubtitleSidecar(item, quiet: true)) return;
    if (!mounted) return;

    // ٤) ولا ده ولا ده: جملة مفهومة للمستخدم.
    if (!mounted) return;
    _snack(
      'الترجمة ماجاتش مع الفيديو. الفيديو اتحفظ عادي، وتقدر تجيبها من زرار «ترجمة» في القايمة.',
    );
  }

  /// قراءة ملف الترجمة اللي نزل مع الفيديو: بيتفتح في شيت بنص السطور
  /// نفسه (من غير التوقيتات)، عشان المستخدم يتأكد إن الترجمة فعلًا
  /// بالعربي قبل ما يعتمد عليها.
  Future<void> _openSubtitleFile(DownloadItem item) async {
    final path = item.subtitlePath;
    if (path == null || path.isEmpty) {
      _snack('مفيش ملف ترجمة محفوظ مع التنزيل ده.');
      return;
    }
    String raw;
    try {
      final file = File(path);
      if (!file.existsSync()) {
        _snack('ملف الترجمة مش موجود على الجهاز، يمكن اتمسح من مدير الملفات.');
        PlayTrace.instance.log(
          'SUBTITLE_OPEN',
          fields: <String, String>{'ok': '0', 'err': 'missing', 'path': path},
        );
        return;
      }
      raw = await file.readAsString();
    } catch (error) {
      _snack('مش قادر أقرا ملف الترجمة.');
      PlayTrace.instance.log(
        'SUBTITLE_OPEN',
        fields: <String, String>{
          'ok': '0',
          'err': 'read_failed',
          'detail': _redact(error.toString()),
        },
      );
      return;
    }
    final lines = <String>[
      for (final cue in parseCues(raw))
        if (cue.text.trim().isNotEmpty) cue.text.trim(),
    ];
    PlayTrace.instance.log(
      'SUBTITLE_OPEN',
      fields: <String, String>{
        'ok': '1',
        'lines': '${lines.length}',
        'lang': item.subtitleLanguage,
      },
    );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.8,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF17140E), Color(0xFF0B0C0E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.fromBorderSide(BorderSide(color: SafiColors.edge)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Text(
                item.subtitleLanguage.isEmpty
                    ? 'الترجمة'
                    : 'الترجمة · ${item.subtitleLanguage}',
                style: SafiText.section,
              ),
              const SizedBox(height: 8),
              Flexible(
                child: lines.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'الملف موجود بس مفيهوش سطور نص.',
                          style: SafiText.meta,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: lines.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            lines[index],
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.6,
                              color: SafiColors.text,
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// هل النص فعلًا بلغة الهدف؟ عربي لازم يكون فيه حروف عربية في نص السطور
  /// على الأقل، وإلا الملف اسمه ar ونصه إنجليزي.
  bool _looksLikeTarget(String code, List<String> texts) {
    if (!code.toLowerCase().startsWith('ar')) return true;
    final arabic = RegExp(r'[\u0600-\u06FF]');
    final hits = texts.where((text) => arabic.hasMatch(text)).length;
    return hits * 2 >= texts.length;
  }

  /// تنزيل مباشر من مصدر سريع: HTTP عادي لملف في كاش التطبيق، وبعدين
  /// نشره في المكتبة. أي رد غير 2xx أو فشل نشر بيرجّع العنصر للمحرك.
  /// تنزيلات سريعة اتلغت: العنصر الملغي مايترجعش للطابور ولا يتعلّم «خلص».
  final Set<String> _fastCancelled = <String>{};

  /// توكن إلغاء لكل صف في المسار السريع: بيتفحص عند كل انتقال (نشر،
  /// استخراج صوت، رجوع للمحرك)، مش بس قبل البدء.
  final Map<String, CancelToken> _cancelTokens = <String, CancelToken>{};

  CancelToken _tokenFor(String id) =>
      _cancelTokens.putIfAbsent(id, CancelToken.new);

  Future<void> _runFastDownload(DownloadItem item, FastSource fast) async {
    final started = DateTime.now();
    final token = _tokenFor(item.id);
    // اتلغى قبل ما يبدأ أصلًا؟ مفيش أي طلب.
    if (token.isCancelled) return;
    PlayTrace.instance.log('PHASE', fields: <String, String>{
      'name': 'fast_download_start',
      'source': fast.kind,
    });
    void trace(String event, Map<String, String> fields) =>
        DiscoveryTrace.instance.log('quality', event, fields: fields);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      // من غير كده Content-Length بيبقى طول الرد المضغوط والبايتات اللي
      // بتوصل مش بتطابقه، فالنسبة والسرعة بيطلعوا غلط.
      ..autoUncompress = false;
    File? temp;
    try {
      if (mounted) {
        setState(() {
          item.phase = DownloadPhase.running;
          item.percent = 0;
          // قبل أول بايت: كلمة تقول إنه بيجهّز، مش ٠% سايبة.
          item.message = 'بيجهّز الملف…';
          item.speedBytesPerSecond = null;
          item.etaSeconds = null;
        });
      }
      final request = await client.getUrl(Uri.parse(fast.url)).timeout(
        const Duration(seconds: 15),
      );
      request.followRedirects = true;
      fast.headers.forEach(request.headers.set);
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (_fastCancelled.contains(item.id) || token.isCancelled) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': 'cancelled',
        });
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'status': '${response.statusCode}',
          'reason': 'http',
        });
        _fallBackToEngine(item);
        return;
      }
      // رد HTML معناه صفحة خطأ أو تحقق، مش فيديو: تنزيله بيكتب ملف تالف
      // بحجم صغير ويبان «خلص».
      final mime = response.headers.contentType?.mimeType.toLowerCase() ?? '';
      if (mime.contains('text/html') || mime.contains('application/json')) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': 'not_media',
          'mime': mime,
        });
        _fallBackToEngine(item);
        return;
      }
      // رد مضغوط: البايتات اللي بتيجي مش الميديا نفسها، والملف بيتكتب تالف
      // بحجم صغير ويبان «خلص». ضغط النقل ممنوع على ميديا، فبننسحب للمحرك.
      final encoding =
          (response.headers.value('content-encoding') ?? '').toLowerCase();
      if (encoding.contains('gzip') || encoding.contains('br')) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': 'encoded',
          'encoding': encoding,
        });
        client.close(force: true);
        _fallBackToEngine(item);
        return;
      }
      // الإجمالي: هيدر الرد الأول، وبعده الحجم المعروف من بيانات الصيغة.
      // يوتيوب بيردّ من غير Content-Length لما الرابط فيه clen أو range،
      // وكان معنى ده إن النسبة ماتتحركش خالص لحد النشر (صفر وبعدها قفزة).
      final total = transferTotal(
        headerTotal: response.contentLength,
        expectedTotal: fast.expectedBytes,
      );
      // مساحة قبل ما نبدأ: الملف معروف الحجم من الرد، فبنقوله بدل ما
      // التنزيل يقطع في النص بعد ما يكون كتب جزء.
      if (total > 0) {
        final free = await _service.freeSpaceBytes();
        if (free != null && free > 0 && total > free) {
          trace('FAST_DOWNLOAD', <String, String>{
            'source': fast.kind,
            'ok': '0',
            'reason': 'no_space',
            'need': '$total',
            'free': '$free',
          });
          client.close(force: true);
          _fastFail(item, 'disk');
          return;
        }
      }
      temp = File(
        '${Directory.systemTemp.path}/fast-${DateTime.now().microsecondsSinceEpoch}.mp4',
      );
      final sink = temp.openWrite();
      var received = 0;
      var lastEmit = DateTime.now();
      var lastNetworkCheck = DateTime.now();
      final meter = SpeedMeter();
      // مهلة سكون: لو النقل وقف ١٥ ثانية من غير بايت، بنفشل وبنرجع للمحرك
      // بدل ما التنزيل يعلّق للأبد.
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        // الإلغاء بيقفل الاتصال فورًا: قبل كده كان بيستنى باقي الملف ينزل
        // والصف يفضل «بيتنزّل» بعد ما المستخدم داس إلغاء.
        if (_fastCancelled.contains(item.id) || token.isCancelled) {
          trace('FAST_DOWNLOAD', <String, String>{
            'source': fast.kind,
            'ok': '0',
            'reason': 'cancelled',
            'bytes': '$received',
          });
          client.close(force: true);
          break;
        }
        // تحويل Wi-Fi لبيانات الموبايل في نص التنزيل: قاعدة «Wi-Fi فقط»
        // لازم تسري على النقل الشغّال كمان، مش على لحظة البدء بس.
        if (_wifiOnly &&
            DateTime.now().difference(lastNetworkCheck).inSeconds >= 3) {
          lastNetworkCheck = DateTime.now();
          await _refreshNetworkType(force: true);
          if (_networkType != 'wifi') {
            trace('FAST_DOWNLOAD', <String, String>{
              'source': fast.kind,
              'ok': '0',
              'reason': 'network_changed',
              'net': _networkType,
              'bytes': '$received',
            });
            client.close(force: true);
            sink.close();
            _fastFail(item, 'mobile');
            return;
          }
        }
        sink.add(chunk);
        received += chunk.length;
        // السرعة والوقت الباقي من نفس البايتات اللي بتيجي، مش من حدث
        // المحرك: ده اللي بيخلي الرقم يطلع بسلاسة زي المسار السريع.
        final now = DateTime.now();
        meter.add(at: now.difference(started), bytes: received);
        // كل ~150 مللي بالكتير: مش rebuild لكل بايت، ومش سكوت لحد آخر
        // ميجابايت. الرقم بيتحرك بنفس إيقاع المسار اللي بيشتغل تمام.
        if (!mounted || now.difference(lastEmit).inMilliseconds < 150) {
          continue;
        }
        lastEmit = now;
        final speed = meter.bytesPerSecond;
        if (total > 0) {
          final percent = (received * 100 / total).clamp(0, 99).toDouble();
          final eta = transferEta(done: received, total: total, speed: speed);
          setState(() {
            item.percent = percent;
            item.message = null;
            item.speedBytesPerSecond = speed > 0 ? speed : null;
            item.etaSeconds = eta;
          });
        } else {
          // إجمالي مجهول (مش في الهيدر ولا في بيانات الصيغة): الرقم اللي
          // بيعرف يتحسب هو اللي نزل وسرعته، والصفر الساكت بيبان كأن
          // التنزيل واقف.
          setState(() {
            item.message = 'نزّل ${formatBytes(received)}';
            item.speedBytesPerSecond = speed > 0 ? speed : null;
            item.etaSeconds = null;
          });
        }
      }
      await sink.flush();
      await sink.close();
      if (_fastCancelled.contains(item.id) || token.isCancelled) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': 'cancelled',
        });
        return;
      }
      // إلغاء بعد آخر بايت وقبل أي انتقال: نفس الفحص عند كل حد.
      if (_fastCancelled.contains(item.id) || token.isCancelled) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': 'cancelled',
          'phase': 'pre_publish',
        });
        return;
      }
      // صف «صوت فقط»: نفس الستريم، وبعد التنزيل بنستخرج الصوت محليًا.
      if (item.kind == FormatKind.audio) {
        final audio = await _service.extractAudio(
          videoPath: temp.path,
          name: _videoStem(item) ?? item.title,
        );
        final okAudio = audio != null && audio['ok'] == '1';
        trace('FAST_AUDIO', <String, String>{
          'source': fast.kind,
          'ok': okAudio ? '1' : '0',
          'ms': '${DateTime.now().difference(started).inMilliseconds}',
          'err': okAudio ? '-' : (audio?['err'] ?? 'failed'),
        });
        final audioPath = audio?['path'] ?? '';
        if (!okAudio || audioPath.isEmpty) {
          _fallBackToEngine(item);
          return;
        }
        if (!mounted) return;
        setState(() {
          item.phase = DownloadPhase.done;
          item.percent = 100;
          item.savedPath = audioPath;
          item.speedBytesPerSecond = null;
          item.etaSeconds = null;
        });
        _persistHistory();
        _pumpQueue();
        return;
      }
      // الإلغاء ممكن يوصل والصوت بيتستخرج أو الملف بينشر: بنفحص قبل
      // النشر، فالصف الملغي مايتعلّمش «خلص» بعد ما المستخدم لغاه.
      if (_fastCancelled.contains(item.id) || token.isCancelled) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': 'cancelled',
          'phase': 'pre_publish_audio',
        });
        return;
      }
      final published = await _service.publishFile(path: temp.path);
      if (published == null || published.isEmpty) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'ms': '${DateTime.now().difference(started).inMilliseconds}',
          'reason': 'publish',
        });
        _fallBackToEngine(item);
        return;
      }
      trace('FAST_DOWNLOAD', <String, String>{
        'source': fast.kind,
        'ok': '1',
        'ms': '${DateTime.now().difference(started).inMilliseconds}',
        'reason': 'direct',
      });
      PlayTrace.instance.log('PHASE', fields: <String, String>{
        'name': 'fast_download_end',
        'ok': '1',
        'ms': '${DateTime.now().difference(started).inMilliseconds}',
      });
      if (!mounted) return;
      setState(() {
        item.phase = DownloadPhase.done;
        item.percent = 100;
        item.savedPath = published;
        item.speedBytesPerSecond = null;
        item.etaSeconds = null;
      });
      // القص بعد النشر على المسار المباشر كمان: المسار ده مابيبعتش أحداث
      // للمحرك، فكان بيخلص من غير ما `_applyTrim` تتندبَه أصلًا — يعني
      // المقطع كان بينزل كامل والقص يتخطى من غير أي سطر في التقرير.
      if (item.hasTrim) await _applyTrim(item);
      _persistHistory();
      _pumpQueue();
    } catch (error) {
      // reason=error لوحده كان بيخلّي التقرير أعمى: بنسجّل نوع الاستثناء
      // وسبب منقّى (الروابط والتوكنز بتتشال) بدل ما نخمّن.
      trace('FAST_DOWNLOAD', <String, String>{
        'source': fast.kind,
        'ok': '0',
        'ms': '${DateTime.now().difference(started).inMilliseconds}',
        'reason': 'error',
        'exc': error.runtimeType.toString(),
        'cause': redactText('$error', limit: 80),
      });
      // الإلغاء بيقفل السوكت، والسوكت المقفول بيرمي استثناء: من غير الفحص
      // ده كان التنزيل الملغي ممكن يرجع يشتغل في الخلفية عن طريق المحرك.
      if (_fastCancelled.contains(item.id) || token.isCancelled) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': 'cancelled',
          'phase': 'exception',
        });
        return;
      }
      final fatal = _fastFatalReason(error);
      if (fatal != null) {
        trace('FAST_DOWNLOAD', <String, String>{
          'source': fast.kind,
          'ok': '0',
          'reason': fatal,
          'phase': 'exception',
        });
        _fastFail(item, fatal);
        return;
      }
      _fallBackToEngine(item);
    } finally {
      client.close(force: true);
      try {
        if (temp != null && temp.existsSync()) temp.deleteSync();
      } catch (_) {}
    }
  }

  /// رجوع للمحرك بعد فشل التنزيل المباشر: العنصر بيرجع الطابور العادي.
  /// سبب فشل مابيتصلحش بمسار تاني: المساحة خلصت أو الشبكة نفسها مقطوعة.
  /// تحويل الحالتين للمحرك كان بيعمل محاولة تانية بتفشل بنفس السبب، والصف
  /// كان بيفضل «في الانتظار» بدل ما يقول المشكلة الحقيقية.
  String? _fastFatalReason(Object error) {
    if (error is FileSystemException) return 'disk';
    final text = '$error'.toLowerCase();
    if (text.contains('no space left') || text.contains('enospc')) return 'disk';
    if (text.contains('network is unreachable') ||
        text.contains('network unreachable')) {
      return 'offline';
    }
    return null;
  }

  /// الصف بيقف على السبب الحقيقي، ومفيش محاولة تانية بتفشل بنفس السبب.
  void _fastFail(DownloadItem item, String reason) {
    if (!mounted) return;
    setState(() {
      item.phase = DownloadPhase.failed;
      item.percent = 0;
      item.speedBytesPerSecond = null;
      item.etaSeconds = null;
      item.message = switch (reason) {
        'disk' => 'المساحة على الجهاز خلصت.',
        'mobile' => 'النت اتحوّل لبيانات الموبايل، والتنزيل واقف على Wi-Fi.',
        _ => 'النت مقطوع.',
      };
      item.friendlyMessage = true;
    });
    _persistHistory();
    _pumpQueue();
  }

  void _fallBackToEngine(DownloadItem item) {
    if (!mounted) return;
    // ملغي = ملغي: مايتحولش لـ«في الانتظار» تاني.
    if (_fastCancelled.contains(item.id) ||
        _tokenFor(item.id).isCancelled ||
        item.phase == DownloadPhase.cancelled) {
      return;
    }
    setState(() {
      item.phase = DownloadPhase.queued;
      item.percent = 0;
    });
    _pumpQueue();
  }

  /// عدّاد فشل الاستخراج المتتالي: اتنين ورا بعض بيعملوا تحديث صامت
  /// للمحرك (مش عطل شبكة ولا مهلة).
  int _extractionFailures = 0;

  /// بيتنادى لما تنزيل يفشل: بيقرر لو ده فشل استخراج يستاهل إصلاح.
  void _noteDownloadFailure(String? message) {
    final text = (message ?? '').toLowerCase();
    final extraction = text.contains('unable to extract') ||
        text.contains('signature') ||
        text.contains('nsig') ||
        text.contains('extractor');
    final transient = text.contains('timed out') ||
        text.contains('timeout') ||
        text.contains('offline') ||
        text.contains('network') ||
        text.contains('connection');
    if (transient || !extraction) return;
    _extractionFailures += 1;
    if (_extractionFailures < 2) return;
    _extractionFailures = 0;
    unawaited(
      _maybeSilentEngineUpdate(_engineUpdatedAt, reason: 'extraction_failure'),
    );
  }

  /// الاختيار المتعدد في نتائج البحث: الدوس العادي بيشغّل زي ما هو،
  /// والدوسة الطويلة بتدخل وضع الاختيار.
  final Set<String> _selectedResults = <String>{};
  bool _selectingResults = false;

  void _enterResultSelection(SearchResult result) {
    setState(() {
      _selectingResults = true;
      _selectedResults.add(result.id);
    });
  }

  void _toggleResultSelection(SearchResult result) {
    setState(() {
      if (!_selectedResults.remove(result.id)) _selectedResults.add(result.id);
      if (_selectedResults.isEmpty) _selectingResults = false;
    });
  }

  /// «تحميل الكل»: كل نتيجة ظاهرة في القايمة تتحدد مرة واحدة.
  ///
  /// الحالة بتتقري من `_searchResults` الحالية، مش من لقطة قديمة، فالنتائج
  /// اللي وصلت بعد آخر تمرير بتتحدد هي كمان.
  void _selectAllResults() {
    if (_searchResults.isEmpty) return;
    setState(() {
      _selectingResults = true;
      _selectedResults
        ..clear()
        ..addAll(_searchResults.map((result) => result.id));
    });
  }

  void _exitResultSelection() {
    setState(() {
      _selectingResults = false;
      _selectedResults.clear();
    });
  }

  /// تنزيل كل النتائج المختارة: صفحة واحدة فيها جودة واحدة للكل.
  ///
  /// الصفحة بتفتح على طول، قبل أي فحص. قبل كده الدوسة كانت بتقفل وضع
  /// الاختيار وتشغّل `probe` على أول نتيجة (سلسلة العملاء الفاشلة بتاخد
  /// حوالي ١٦ ثانية قبل ما تجرّب android)، والدفعة كلها كانت مستنية الفحص
  /// ده — ولو الفحص رمى استثناء غير متوقع، كان مفيش سناك ومفيش صف ومفيش
  /// أي حاجة تحصل: «دوست تنزيل ومفيش حاجة».
  Future<void> _downloadSelectedResults() async {
    final wanted = _searchResults
        .where((result) => _selectedResults.contains(result.id))
        .toList();
    if (wanted.isEmpty) {
      // مفيش رجوع صامت: الشريط بيقول «N محددين»، فالدوسة لازم ترد بحاجة.
      _snack('اختار فيديو واحد على الأقل.');
      return;
    }
    final items = <PlaylistItem>[
      for (final result in wanted)
        PlaylistItem(
          id: result.id,
          title: result.title,
          url: result.url,
          durationSeconds: result.durationSeconds,
          thumbnailUrl: result.thumbnailUrl,
        ),
    ];
    await _startBulkDownloads(items, clearSelection: true);
  }

  /// صفحة التنزيل الجماعي: جودة واحدة للكل، والعناصر بتبدأ مع بعض.
  ///
  /// نفس الصفحة من نتائج البحث ومن شيت القائمة، عشان الزرار في المكانين
  /// يقول «تنزيل» ويعمل نفس الحاجة — قبل كده شيت القائمة كان بيفحص أول
  /// عنصر ويحطّ سؤال جودة تاني في السكة.
  Future<void> _startBulkDownloads(
    List<PlaylistItem> items, {
    bool clearSelection = false,
  }) async {
    if (items.isEmpty) return;
    final start = await Navigator.of(context).push<BulkStart>(
      MaterialPageRoute<BulkStart>(
        builder: (_) => BulkDownloadScreen(items: items, onPlay: _playBulkItem),
      ),
    );
    // رجع من غير ما يبدأ: الاختيار بيفضل زي ما هو، ومفيش أي حاجة اتغيرت.
    if (start == null || !mounted) return;
    final created = await _enqueuePlaylist(
      start.items,
      start.quality.toOption(),
      const <DownloadOption>[],
      subtitle: start.subtitle,
      hardSubtitle: start.subtitle != null && start.burn,
      transcript: start.subtitle != null && start.transcript,
    );
    // الاختيار بيتشال بعد ما الطابور استلم فعلًا. قبل كده كان بيتشال قبل
    // الإضافة، فلو الإضافة وقعت الاختيار كان بيضيع والمستخدم يبدأ من أول.
    if (!mounted) return;
    if (clearSelection && (created.isNotEmpty || start.items.isEmpty)) {
      _exitResultSelection();
    }
  }

  /// شاشة «إعدادات التنزيل»: أربع إعدادات، وكل تغيير بيتحفظ على طول.
  Future<void> _openDownloadSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DownloadSettingsScreen(
          settings: _downloadSettings,
          onChanged: (next) {
            setState(() => _downloadSettings = next);
            unawaited(_storage.saveDownloadSettings(next));
          },
          pickFolder: () => _service.pickDownloadFolder(),
          resetFolder: () async {
            // الافتراضي معناه: شجرة SAF تتمسح، والنشر يرجع لـMediaStore.
            await _service.resetDownloadFolder();
            final next =
                _downloadSettings.copyWith(folder: defaultDownloadFolder);
            setState(() => _downloadSettings = next);
            await _storage.saveDownloadSettings(next);
          },
        ),
      ),
    );
  }

  /// دوسة على صف في صفحة الدفعة: المشغّل بيفتح على طول.
  ///
  /// اللي خلص بيتشغّل من الملف اللي على الجهاز، واللي في الطابور أو شغّال
  /// بيتشغّل بث من نفس الرابط — التنزيل مابيتلمسش ولا بيتوقف.
  Future<void> _playBulkItem(PlaylistItem item, List<PlaylistItem> batch) async {
    if (!mounted) return;
    String? local;
    for (final download in _downloads) {
      if (download.url != item.url) continue;
      if (download.phase != DownloadPhase.done) continue;
      final path = download.savedPath;
      if (path != null && path.isNotEmpty) {
        local = path;
        break;
      }
    }
    // القايمة اللي المشغّل بيتنقّل فيها: نفس الدفعة اللي المستخدم شايفها،
    // واللي هو داس عليه هو اللي شغّال.
    final queue = <PlayerQueueItem>[
      for (final entry in batch)
        PlayerQueueItem(
          title: displayTitle(entry.title),
          url: entry.url,
          isLocal: false,
        ),
    ];
    final startIndex = batch.indexWhere((entry) => entry.url == item.url);
    _playerOpenCount += 1;
    try {
      // شاشة التمويه مابتحبسش المشغّل: لو المستخدم داس تشغيل، الشاشة
      // بتتقفل والمشغّل بيظهر على طول. النص والزرار زي ما هما، اللي اتغيّر
      // بس إن المشغّل مابيستناش.
      if (_veilVisible && mounted) {
        setState(() => _veilVisible = false);
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerScreen(
            title: displayTitle(item.title),
            url: local ?? item.url,
            isLocal: local != null,
            isYouTube: siteRouteFor(item.url) == SiteRoute.safiSearch,
            visitorData: _innerTube.visitorData,
            queue: queue,
            queueIndex: startIndex < 0 ? 0 : startIndex,
          ),
        ),
      );
    } finally {
      if (_playerOpenCount > 0) _playerOpenCount -= 1;
    }
  }

  /// المحرك اتسخّن في الجلسة دي (python + ffmpeg جاهزين). بيتسجّل في
  /// تقرير بدء التنزيل عشان نعرف إذا كان الوقت ده اتعدّى ولا لأ.
  bool _engineWarm = false;

  Future<void> _warmEngine() async {
    if (_engineWarm) return;
    await _service.warmEngine();
    _engineWarm = true;
  }

  /// آخر مصدر سريع نجح (فيسبوك/تيك توك): بيمشي معه هيدرات التشغيل.
  FastSource? _lastFastSource;

  /// آخر مزوّد ترجمة اشتغل في الجلسة: بيتكتب في سطر الدمج.
  String? _lastSubtitleProvider;

  /// بيحط ملف الترجمة جوّه الفيديو المنزّل (mov_text). لو فشل، الملف
  /// الأصلي بيفضل زي ما هو والترجمة بتفضل جنبه — مفيش داعي نخسر فيديو
  /// عشان دمج.
  Future<void> _embedSidecarIntoVideo(DownloadItem item, String lang) async {
    final sidecar = item.subtitlePath;
    final video = item.savedPath;
    if (sidecar == null || video == null || video.isEmpty) return;
    final started = DateTime.now();
    var err = '-';
    var detail = '-';
    Map<String, String>? result;
    try {
      result = await _service.embedSidecar(
        videoPath: video,
        subtitlePath: sidecar,
        language: _iso3(lang),
      );
      if (result == null) {
        err = 'no_result';
      } else if (result['ok'] != '1') {
        // المرحلة والسبب من الكوتلن نفسه: «فشل» من غير مرحلة مش تشخيص.
        err = (result['err'] ?? '').isEmpty ? 'failed' : result['err']!;
        detail = (result['detail'] ?? '').isEmpty ? '-' : result['detail']!;
      }
    } catch (error) {
      err = 'exception';
      final text = error.toString();
      detail = text.length > 300 ? text.substring(0, 300) : text;
    }
    final embedded = result != null && result['ok'] == '1';
    PlayTrace.instance.log(
      'SUBTITLE_EMBED',
      fields: <String, String>{
        'ok': embedded ? '1' : '0',
        'lang': _iso3(lang),
        'provider': _lastSubtitleProvider ?? 'none',
        'ms': '${DateTime.now().difference(started).inMilliseconds}',
        'err': err,
        'detail': _redact(detail),
      },
    );
    if (embedded && mounted) {
      final newVideo = result['videoPath'] ?? '';
      final newSubtitle = result['subtitlePath'] ?? '';
      setState(() {
        item.subtitleEmbedded = true;
        // الدمج بينشر صف جديد ويمسح القديم: العنصر لازم يمسك الملف اللي
        // عاش بالاسم النظيف، هو والترجمة اللي اتعادت تسميتها معاه.
        if (newVideo.isNotEmpty && newVideo != video) item.savedPath = newVideo;
        if (newSubtitle.isNotEmpty && newSubtitle != sidecar) {
          item.subtitlePath = newSubtitle;
        }
      });
      _persistHistory();
    }
  }

  /// كود ISO 639-2 لسطر الأثر (نفس اللي بيتكتب في الميتاداتا).
  String _iso3(String code) {
    // الكود بيوصل بصيغتين: ar و ar-SA و ar_AR. القسمة على '-' بس كانت
    // بتخلّي ar_AR يطلع und في التقرير.
    switch (code.toLowerCase().split(RegExp(r'[-_]')).first) {
      case 'ar':
        return 'ara';
      case 'en':
        return 'eng';
      case 'fr':
        return 'fre';
      case 'de':
        return 'ger';
      case 'es':
        return 'spa';
      case 'tr':
        return 'tur';
      case 'ru':
        return 'rus';
      case 'hi':
        return 'hin';
      case 'ur':
        return 'urd';
      case 'id':
        return 'ind';
      default:
        return 'und';
    }
  }

  /// بيقص النص لحد ما طوله بعد ترميز الرابط يبقى تحت الحد.
  String _encodedFit(String text, int limit) {
    if (Uri.encodeQueryComponent(text).length <= limit) return text;
    var end = text.length;
    while (end > 0 &&
        Uri.encodeQueryComponent(text.substring(0, end)).length > limit) {
      end -= math.max(1, end ~/ 20);
    }
    return text.substring(0, end);
  }

  /// ترجمة نصوص السطور: Google gtx الأول، MyMemory التاني. بيرجّع النصوص
  /// واسم المزوّد، أو null لو مفيش مزوّد رجّع ترجمة كاملة.
  Future<({List<String> texts, String provider})?> _translateCues(
    List<Cue> cues,
    String target,
    String source,
  ) async {
    final texts = <String>[
      for (final cue in cues) cue.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ];
    if (texts.isEmpty) return null;
    final sl = source.toLowerCase().split('-').first;
    final tl = target.toLowerCase().split('-').first;
    if (sl.isEmpty || tl.isEmpty || sl == tl) return null;
    final google = await _googleTranslate(texts, sl, tl);
    if (google != null) return (texts: google, provider: 'gtx');
    final memory = await _myMemoryTranslate(texts, sl, tl);
    if (memory != null) return (texts: memory, provider: 'mymemory');
    return null;
  }

  /// Google gtx: بيرجّع النص في مقاطع؛ بنجمعها وبنقسّمها على السطور، ولو
  /// عدد السطور مش مطابق بيرجّع null بدل ما يخبّط التوقيتات.
  Future<List<String>?> _googleTranslate(
    List<String> texts,
    String sl,
    String tl,
  ) async {
    final out = <String>[];
    var index = 0;
    while (index < texts.length) {
      final chunk = <String>[];
      var size = 0;
      while (index < texts.length && size + texts[index].length < 1500) {
        chunk.add(texts[index]);
        size += texts[index].length + 1;
        index++;
      }
      if (chunk.isEmpty) {
        chunk.add(texts[index]);
        index++;
      }
      final got = await _googleLines(chunk, sl, tl);
      if (got == null) return null;
      out.addAll(got);
    }
    return out.length == texts.length ? out : null;
  }

  /// بيرجّع سطور بعدد السطور اللي دخلت بالظبط. لو المزوّد دمج أو ضيّع سطر،
  /// الدفعة بتتقسم نصين وتتعاد أصغر — عشان التوقيتات ماتزحلقش.
  Future<List<String>?> _googleLines(
    List<String> chunk,
    String sl,
    String tl,
  ) async {
    final got = await _googleChunk(chunk, sl, tl);
    if (got != null) return got;
    if (chunk.length <= 1) return null;
    final mid = chunk.length ~/ 2;
    final head = await _googleLines(chunk.sublist(0, mid), sl, tl);
    if (head == null) return null;
    final tail = await _googleLines(chunk.sublist(mid), sl, tl);
    if (tail == null) return null;
    return <String>[...head, ...tail];
  }

  Future<List<String>?> _googleChunk(
    List<String> chunk,
    String sl,
    String tl,
  ) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
        'client': 'gtx',
        'sl': sl,
        'tl': tl,
        'dt': 't',
        'q': chunk.join('\n'),
      });
      final request = await client.getUrl(uri).timeout(
        const Duration(seconds: 12),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) return null;
      // رد غير JSON معناه بلوك من جوجل، مش ترجمة.
      final dynamic decoded = jsonDecode(body);
      if (decoded is! List || decoded.isEmpty) return null;
      final segments = decoded.first;
      if (segments is! List) return null;
      final joined = StringBuffer();
      for (final segment in segments) {
        if (segment is List && segment.isNotEmpty && segment.first is String) {
          joined.write(segment.first as String);
        }
      }
      final lines = joined.toString().split('\n');
      if (lines.length != chunk.length) return null;
      return lines;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// MyMemory: سطر سطر، بحد أقصى ٥٠٠ حرف للطلب. أي رد حد استخدام أو
  /// تحذير بيرجّع null (فشل، مش نجاح).
  Future<List<String>?> _myMemoryTranslate(
    List<String> texts,
    String sl,
    String tl,
  ) async {
    final out = <String>[];
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    try {
      for (var i = 0; i < texts.length; i++) {
        final text = texts[i];
        if (text.isEmpty) {
          out.add(text);
          continue;
        }
        final uri = Uri.https('api.mymemory.translated.net', '/get', {
          // الخدمة بتحسب الطول بعد ترميز الرابط، والعربي بيتضاعف ترميزه
          // (كل حرف = ٩ حروف). فبنقص لحد ما الطول المرمّز يبقى تحت ٤٠٠.
          'q': _encodedFit(text, 400),
          'langpair': '$sl|$tl',
        });
        final request = await client.getUrl(uri).timeout(
          const Duration(seconds: 12),
        );
        final response = await request.close().timeout(
          const Duration(seconds: 20),
        );
        final body = await response.transform(utf8.decoder).join();
        if (response.statusCode != 200) return null;
        final dynamic decoded = jsonDecode(body);
        if (decoded is! Map) return null;
        final status = decoded['responseStatus'];
        if (status is num && status != 200) return null;
        final data = decoded['responseData'];
        if (data is! Map) return null;
        final translated = data['translatedText'];
        if (translated is! String || translated.trim().isEmpty) return null;
        // رسايل الحد بتوصل جوه النص نفسه، مش كود خطأ.
        final lower = translated.toLowerCase();
        if (lower.contains('mymemory warning') ||
            lower.contains('query length limit') ||
            lower.contains('invalid') && lower.contains('language')) {
          return null;
        }
        out.add(translated.trim());
        // فاصل قصير: الخدمة المجانية بتحد الطلبات المتلزقة.
        if (i % 5 == 4) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
      return out.length == texts.length ? out : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// بيكتب الترجمة جنب الفيديو بصيغة srt. بيرجّع true لو اتحفظ.
  Future<bool> _writeSubtitleCues(
    DownloadItem item,
    List<Cue> cues,
    SubtitleTrack track,
  ) async {
    cues = _clipCues(item, cues);
    if (cues.isEmpty) return false;
    // اسم فريد لكل عملية: تنزيلين لنفس العنوان في نفس الوقت كانوا بيكتبوا
    // على نفس الملف المؤقت.
    final saveStart = DateTime.now();
    // الاسم المؤقت مابيشيلش رقم الصف: صفوف التنزيل اللي لسه شغالة اسمها
    // «pending-...»، وكانت بتطلع في اسم الترجمة المنشورة. الميكروثانية
    // لوحدها كافية للتفريق بين عمليتين متزامنتين.
    final unique = '${DateTime.now().microsecondsSinceEpoch}';
    // اسم الملف بلغة الترجمة المطلوبة، مش لغة المصدر: المشغل بيدوّر على
    // «اسم الفيديو.en.srt»، ولو سمّيناه بلغة المصدر مش هيلاقيه.
    final wantedCode = (track.translateTo ?? '').trim().isNotEmpty
        ? track.translateTo!.trim()
        : track.code;
    final temp = File(
      '${Directory.systemTemp.path}/$unique-${subtitleFileName(item.title, wantedCode)}',
    );
    try {
      await temp.writeAsString(cuesToSrt(cues), flush: true);
      final saved = await _service.publishSubtitle(
        path: temp.path,
        videoName: _videoStem(item),
      );
      if (!mounted) return false;
      final ok = saved != null && saved.isNotEmpty;
      PlayTrace.instance.log(
        'SUBTITLE_SAVE',
        fields: <String, String>{
          'ok': ok ? '1' : '0',
          'lang': _iso3(track.code),
          'ms': '${DateTime.now().difference(saveStart).inMilliseconds}',
          'err': ok ? '-' : 'publish_failed',
        },
      );
      if (!ok) return false;
      setState(() => item.subtitlePath = saved);
      _persistHistory();
      return true;
    } catch (error) {
      PlayTrace.instance.log(
        'SUBTITLE_SAVE',
        fields: <String, String>{
          'ok': '0',
          'lang': _iso3(track.code),
          'ms': '${DateTime.now().difference(saveStart).inMilliseconds}',
          'err': error.toString().substring(
            0,
            error.toString().length > 60 ? 60 : error.toString().length,
          ),
        },
      );
      return false;
    } finally {
      try {
        if (temp.existsSync()) temp.deleteSync();
      } catch (_) {
        // ملف مؤقت، مش مشكلة.
      }
    }
  }

  /// اسم ملف الفيديو من غير امتداده: الترجمة بتاخده عشان المشغّل يلاقيها
  /// حتى لو MediaStore غيّر اسم الفيديو.
  String? _videoStem(DownloadItem item) {
    final path = item.savedPath;
    if (path == null || path.isEmpty) return null;
    final name = path.split(RegExp(r'[\\/]')).last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  /// رابط ترجمة جديد لنفس اللغة من الفحص: بيتنادى مرة واحدة لما الرابط
  /// المحفوظ يرفض (403/410/جسم فاضي).
  Future<SubtitleTrack?> _freshSubtitleTrack(DownloadItem item) async {
    final id = item.videoId ?? youtubeVideoId(item.url ?? _lastUrl);
    if (id == null) return null;
    final player = await _innerTube.player(id);
    if (player == null) return null;
    if (player.translationLanguages.isNotEmpty) {
      _translationLanguages = player.translationLanguages;
    }
    final wanted = item.subtitle;
    if (wanted == null) return null;
    for (final track in player.subtitles) {
      if (track.code == wanted.code && track.auto == wanted.auto) {
        return track.translatedTo(wanted.translateTo ?? '') ?? track;
      }
    }
    return null;
  }

  /// بيجيب نصوص الترجمة من رابطها. بيرجّع null لو أي حاجة مش مظبوطة:
  /// رد مش 200، أو جسم فاضي (يوتيوب بيرد 200 بجسم فاضي لما الرابط ينتهي)،
  /// أو نص مش مفهوم.
  Future<List<Cue>?> _fetchSubtitleCues(
    String url, {
    Map<String, Object?>? diag,
    String trackCode = '',
  }) async {
    // كولداون شغّال على نفس الهوست واللغة: مفيش طلب خالص.
    // الكولداون على الطلبات المترجَمة بس: 429 على (ar-en-GB) مش معناه إن
    // المسار الأصلي (en) مقفول. ده اللي كان بيقفل en وهو شغّال.
    final cooldownKey = SubtitleCooldown.keyFor(
      url: url,
      trackCode: trackCode,
      translated: url.contains('tlang='),
    );
    final left = _subtitleCooldown.secondsLeft(cooldownKey, DateTime.now());
    if (left > 0) {
      diag?['err'] = 'cooldown';
      diag?['cooldown'] = left;
      return null;
    }
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.acceptLanguageHeader, 'ar,en;q=0.8');
      // نفس visitorData بتاع الجلسة: يوتيوب بيربط رابط الترجمة بيه، ومن
      // غيره بيرد 200 بجسم فاضي.
      final visitor = _innerTube.visitorData;
      if (visitor != null && visitor.isNotEmpty) {
        request.headers.set('X-Goog-Visitor-Id', visitor);
      }
      var response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      diag?['http'] = response.statusCode;
      // 429 مش «مفيش ترجمة»: يوتيوب بيهدّي الطلبات المتكررة ويرجّع الرابط
      // شغّال بعد لحظة. محاولة تانية بعد وقفة قصيرة بتنجح غالبًا، والقفل
      // الطويل بعد أول 429 كان بيمنع أي محاولة تانية خالص.
      if (response.statusCode == 429) {
        await response.drain<void>();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        final retry = await client.getUrl(Uri.parse(url));
        retry.headers.set(HttpHeaders.acceptLanguageHeader, 'ar,en;q=0.8');
        final visitorAgain = _innerTube.visitorData;
        if (visitorAgain != null && visitorAgain.isNotEmpty) {
          retry.headers.set('X-Goog-Visitor-Id', visitorAgain);
        }
        response = await retry.close().timeout(const Duration(seconds: 8));
        diag?['http'] = response.statusCode;
        diag?['retry'] = 1;
      }
      if (response.statusCode == 429) {
        // لسه بيرفض: قفل قصير بس (٤٥ ثانية)، والتصاعد بعده لو اتكرر.
        diag?['err'] = '429';
        diag?['cooldown'] = _subtitleCooldown.register429(
          cooldownKey,
          DateTime.now(),
        );
        return null;
      }
      if (response.statusCode != 200) return null;
      final raw = await response.transform(utf8.decoder).join();
      diag?['bytes'] = raw.length;
      if (raw.trim().isEmpty) return null;
      final cues = parseCues(raw);
      if (cues.isEmpty) diag?['err'] = 'no_cues';
      return cues.isEmpty ? null : cues;
    } catch (error) {
      diag?['err'] = error.runtimeType.toString();
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// سطر واحد للتقرير عن كل محاولة ترجمة، نجحت أو فشلت.
  ///
  /// من غيره التقرير بيقول «مفيش ترجمة» وإحنا بنخمّن تاني: السطر ده بيفرّق
  /// بين رابط مش موجود، و429 من timedtext، وجسم فاضي، وفشل كتابة.
  void _logSubtitleSave({
    required SubtitleTrack track,
    required String? url,
    required Map<String, Object?> diag,
    required String? dest,
    required bool saved,
    String caller = 'sidecar',
  }) {
    PlayTrace.instance.log(
      'SAFI_SUBTITLE_SAVE',
      fields: <String, String>{
        'caller': caller,
        'track': (track.translateTo ?? track.code),
        'url': url == null ? 'missing' : 'present',
        // اللي بيتكتب فعلًا ملف SRT (cuesToSrt)، والمصدر اللي اتجاب vtt.
        // الحقل كان بيقول vtt دايمًا، فالتقرير كان بيوهم إن VTT اتكتب
        // باسم .srt.
        'fmt': 'srt',
        'src': 'vtt',
        'http': '${diag['http'] ?? 0}',
        'bytes': '${diag['bytes'] ?? 0}',
        'dest': dest == null || dest.isEmpty ? '-' : dest,
        'saved': saved ? '1' : '0',
        'err': redactText('${diag['err'] ?? ''}', limit: 40),
      },
    );
  }

  /// ملف ترجمة جنب الفيديو من الرابط اللي جه مع الاستخراج.
  ///
  /// بيرجّع true لو الملف اتحفظ. الرابط المحفوظ بيستخدم مرة واحدة بس: لو
  /// رفض، بنجيب رابط جديد من الفحص (مرة واحدة) ونحاول تاني.
  Future<bool> _saveSubtitleSidecar(
    DownloadItem item, {
    bool quiet = false,
  }) async {
    final track = item.subtitle;
    if (track == null) return false;
    if (item.subtitlePath != null || item.subtitleEmbedded) return true;

    var resolved = track;
    var refreshed = false;
    for (var attempt = 0; attempt < 2; attempt++) {
      final diag = <String, Object?>{'http': 0, 'bytes': 0, 'err': ''};
      final url = resolved.urlFor(fmt: 'vtt');
      var saved = false;
      if (url != null && url.isNotEmpty) {
        final cues = await _fetchSubtitleCues(url, diag: diag);
        if (cues != null) {
          saved = await _writeSubtitleCues(item, cues, resolved);
        }
      }
      _logSubtitleSave(
        track: resolved,
        url: url,
        diag: diag,
        dest: item.subtitlePath,
        saved: saved,
        caller: 'sidecar',
      );
      if (saved) return true;
      if (refreshed) break;
      final fresh = await _freshSubtitleTrack(item);
      if (fresh == null) break;
      resolved = fresh;
      refreshed = true;
    }
    if (!quiet && mounted) {
      _snack(
        'الترجمة ماجاتش مع الفيديو. الفيديو اتحفظ عادي، وتقدر تجيب الترجمة من زرار «ترجمة» في القايمة.',
      );
    }
    return false;
  }

  /// بيبدأ مهمة التجهيز ويربطها بمعرّفها، وأي فشل في البداية بيرجع للمستخدم
  /// كخطأ واحد مفهوم بدل ما يفضل مستني للأبد.
  Future<void> _startWatchJob(
    FormatOption option,
    Completer<String> completer,
    void Function(double percent) onProgress,
  ) async {
    final url = _lastUrl.trim();
    if (url.isEmpty) {
      if (!completer.isCompleted) {
        completer.completeError(
          const WatchPrepareError('افتح الفيديو تاني، الرابط مش متاح.'),
        );
      }
      return;
    }
    try {
      final jobId = await _service.startDownload(
        url: url,
        option: option,
        folder: _folder,
        wifiOnly: _wifiOnly,
        prepareOnly: true,
      );
      _watchJobs[jobId] = (completer, onProgress);
      _activeWatchJobId = jobId;
    } catch (error) {
      if (!completer.isCompleted) {
        completer.completeError(
          WatchPrepareError(
            error is YtdlpUnavailable ? error.message : watchPrepareFailure,
          ),
        );
      }
    }
  }

  /// مهام التجهيز للمشاهدة: معرّف المهمة ← (الانتظار، تحديث النسبة).
  final Map<String, (Completer<String>, void Function(double))> _watchJobs =
      <String, (Completer<String>, void Function(double))>{};

  bool _preparingWatch = false;

  /// مهمة التجهيز اللي المستخدم مستنيها دلوقتي: زرار الإلغاء بيقتلها.
  String? _activeWatchJobId;

  /// إلغاء تجهيز المشاهدة: العملية بتتقتل في المحرك، والانتظار بيتقفل
  /// برسالة مفهومة، ومفيش حاجة بتفضل شغالة في الخلفية.
  Future<void> _cancelWatchJob() async {
    final jobId = _activeWatchJobId;
    _activeWatchJobId = null;
    if (jobId == null) return;
    final pending = _watchJobs.remove(jobId);
    PlayTrace.instance.log(
      'PREPARE_CANCEL',
      fields: <String, String>{'job': '1'},
    );
    try {
      await _service.cancel(jobId);
    } catch (_) {
      // الإلغاء مش مضمون: المهم إن الواجهة مابتعلّقش.
    }
    if (pending != null && !pending.$1.isCompleted) {
      pending.$1.completeError(
        const WatchPrepareError('اتلغى التجهيز. جرّب تاني لما تحب.'),
      );
    }
  }

  /// بلوك «بنجهّز الفيديو» المموّه: بيتقفل أول ما البيانات توصل أو بعد ١٠
  /// ثواني (وساعتها الشيت بيكمّل بهيكل متحرك).
  bool _prepareOverlayOpen = false;
  Timer? _prepareOverlayTimer;

  /// الشيت اتفتح خلاص للرابط ده؟
  bool _sheetOpened = false;

  /// كارت التحديث اتقفل في الفتحة دي؟ (بيترجع false مع كل تشغيل جديد).
  bool _updatePromptShown = false;

  /// كارت التحديث بعد شاشة «صلّي على النبي»: مرة واحدة في الفتحة، وبس لما
  /// فيه نسخة أحدث. X بيقفله للفتحة دي بس.
  /// بيظهر البلوك المموّه وهو بيجهّز، وبيرجع يتقفل من مكانه.
  void _showPrepareOverlay({bool handOver = true}) {
    if (_prepareOverlayOpen || !mounted) return;
    _prepareOverlayOpen = true;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'preparing',
      // تمويه مش سواد: الشاشة اللي ورا البلوك بتفضل باينة.
      barrierColor: const Color(0x59000000),
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, _, _) => PreparingOverlay(onCancel: _cancelPreparing),
    );
    _prepareOverlayTimer?.cancel();
    // في مسار التشغيل المباشر مفيش شيت يكمّل فيه: البلوك بيفضل لحد ما البيانات
    // توصل أو الفحص يفشل، مش بيتحوّل لشيت جودة. ومهما حصل، ليه سقف: بلوك
    // معلّق للأبد أسوأ من رسالة.
    _prepareOverlayTimer = handOver
        ? Timer(const Duration(seconds: 10), _handOverToSheet)
        : Timer(const Duration(seconds: 50), _prepareOverlayWatchdog);
  }

  /// سقف البلوك في مسار التشغيل المباشر: بيقفل ويقول جملة مفهومة.
  void _prepareOverlayWatchdog() {
    if (!mounted || !_prepareOverlayOpen) return;
    _hidePrepareOverlay();
    setState(() => _error = tooSlowMessage);
  }

  /// «إلغاء» في بلوك التجهيز: البلوك يقفل، والفحص الشغّال يتلغي من المحرك.
  void _cancelPreparing() {
    _hidePrepareOverlay();
    unawaited(_service.cancelProbe());
    if (mounted) setState(() => _probing = false);
  }

  void _hidePrepareOverlay() {
    _prepareOverlayTimer?.cancel();
    _prepareOverlayTimer = null;
    if (!_prepareOverlayOpen) return;
    _prepareOverlayOpen = false;
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  /// ١٠ ثواني عدّوا والمحرك لسه شغّال: البلوك بيقفل والشيت بيفتح بهيكل
  /// متحرك، عشان مايفضلش قدامه شاشة واقفة.
  void _handOverToSheet() {
    if (!mounted) return;
    _hidePrepareOverlay();
    if (_sheetOpened) return;
    final media = _media;
    if (media == null) return;
    _sheetOpened = true;
    unawaited(_openQualitySheet());
  }

  void _maybeShowUpdatePrompt() {
    if (!mounted || _veilVisible || _welcomePending) return;
    if (!shouldShowUpdatePrompt(
      status: _updateStatus,
      alreadyShown: _updatePromptShown,
    )) {
      return;
    }
    _updatePromptShown = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      // مودال حقيقي: ستارة غامقة على الشاشة كلها، والكارت لوحده فوقها — مش
      // بلوك بيقعد فوق نص تاني.
      barrierColor: const Color(0xC4000000),
      builder: (dialogContext) => UpdatePromptCard(
        version: _updateInfo?.versionCode.toString(),
        onUpdate: () {
          Navigator.of(dialogContext).pop();
          unawaited(_installUpdate());
        },
        onDismiss: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  /// الدوسة على علامة التشغيل في كارت الفيديو: بنجهّز نسخة تتشغّل ونفتح
  /// المشغّل على طول، من غير شيت جودة. زرار «اختر الجودة» بيفضل بيفتح الشيت.
  Future<void> _playMedia() async {
    final media = _media;
    if (media == null || _preparingWatch) return;
    // الأساسي: ستريم مباشر جواه صوت. المشغّل بيفتح على طول والفيديو بيشتغل
    // من الشبكة، ومفيش أي تنزيل قبل التشغيل.
    final trace = PlayTrace.instance;
    trace.begin(videoHash: PlayTrace.hashVideo(_lastUrl), source: media.source);
    trace.log(
      'RESOLVE_BEGIN',
      fields: <String, String>{'from': 'probe_payload'},
    );
    // DASH الأول: نفس المسار اللي بيمشي من كارت النتيجة. قبل كده العلامة
    // دي كانت بتعدّي على الـDASH خالص وتروح على التجهيز.
    final dashTarget = await _dashTarget(media);
    if (dashTarget != null) {
      if (!mounted) return;
      _playerOpenCount += 1;
      try {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(
              title: displayTitle(media.title),
              url: dashTarget.url,
              quality: dashTarget.quality ?? '',
              subtitles: dashTarget.subtitles,
              visitorData: _innerTube.visitorData,
              isLocal: dashTarget.isLocal,
              isDash: dashTarget.isDash,
              httpHeaders: dashTarget.httpHeaders,
              isYouTube: _isYouTubeSource(media),
            ),
          ),
        );
      } finally {
        if (_playerOpenCount > 0) _playerOpenCount -= 1;
        unawaited(_dashHost.close());
      }
      return;
    }
    // قرار واحد: ستريم أو تجهيز. طالما فيه ستريم، مسار التنزيل مابيتفتحش.
    final resolveStarted = DateTime.now();
    final route = playbackRouteFor(media.formats);
    final stream = route.stream;
    trace.log(
      'RESOLVE_END',
      fields: <String, String>{
        'success': stream == null ? '0' : '1',
        'format': stream?.formatId ?? '-',
        'protocol': stream == null ? '-' : 'https',
        // الزمن الحقيقي للقرار، مش صفر مكتوب.
        'ms': '${DateTime.now().difference(resolveStarted).inMilliseconds}',
      },
    );
    await launchPlayback(
      formats: media.formats,
      onStream: (picked) async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(
              title: displayTitle(media.title),
              url: picked.playUrl!,
              quality: picked.label,
              subtitles: media.subtitles,
              isLocal: false,
              visitorData: _innerTube.visitorData,
              isYouTube: _isYouTubeSource(media),
            ),
          ),
        );
      },
      onPrepare: (source) async {
        trace.log(
          'FALLBACK_BEGIN',
          fields: <String, String>{'reason': 'no_stream_url'},
        );
        await _prepareAndPlay(media, source, trace);
      },
      onNothing: () {
        _snack(
          'الرابط ده مالوش فيديو يتشغّل. جرّب «اختر الجودة» لو عايز تنزّله.',
        );
      },
    );
  }

  /// إثبات إن رابط الستريم بيتحرك فعلًا: ميجا واحدة ومعدل حقيقي.
  ///
  /// 206 على بايتين مش دليل، وده اللي كان بيفتح المشغّل على رابط واقف
  /// ١٥ ثانية وبعدها يفشل. لو القياس نفسه فشل (قناة مش موجودة) بنسمح:
  /// الشك مش سبب لمنع التشغيل.
  Future<bool> _provePlayable(String url) async {
    // المانيفست ملف صغير (٥-٥٠ كيلوبايت): قراءته كاملة بتحسب سرعة
    // وهمية منخفضة، فبنقبله بالحالة والجسم بس.
    final manifest = url.contains('.m3u8') || url.contains('.mpd');
    final result = await StreamProbe().run(
      url,
      bytes: manifest ? 64 : 256 * 1024,
    );
    if (result == null) return true;
    final served = result.status >= 200 && result.status <= 299;
    // ٨٠ كيلوبايت/ثانية: 360p محتاج ٥٥-٨٠، ويوتيوب أحيانًا بيسلّم
    // أبطأ من كده على الموبايل. الرقم تقدير، والتقرير الجاي يصححه.
    final ok = manifest
        ? served && (result.isHlsManifest || result.isDashManifest)
        : served && result.bytesPerSecond >= 80 * 1024;
    PlayTrace.instance.log(
      'PLAYER_PROOF',
      fields: <String, String>{
        'status': '${result.status}',
        'read': '${result.read}',
        'ms': '${result.ms}',
        'bps': '${result.bytesPerSecond}',
        'kind': manifest ? 'manifest' : 'media',
        'ok': ok ? '1' : '0',
      },
    );
    return ok;
  }

  /// الاحتياطي: تجهيز نسخة (تنزيل + دمج) وتشغيلها. ده مسار التنزيل الأصلي
  /// زي ما هو، وبيتفتح بس لما مفيش ستريم.
  Future<void> _prepareAndPlay(
    MediaInfo media,
    FormatOption source,
    PlayTrace trace,
  ) async {
    _preparingWatch = true;
    final percent = ValueNotifier<double?>(null);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PreparingDialog(
          percent: percent,
          onCancel: _cancelWatchJob,
        ),
      ),
    );
    try {
      final path = await prepareForWatch(
        source,
        (value) => percent.value = value,
      );
      trace.log('FALLBACK_END', fields: <String, String>{'success': '1'});
      if (!mounted) return;
      final navigator = Navigator.of(context);
      navigator.pop();
      trace.log('PLAYER_PUSH_BEGIN', fields: <String, String>{'from': 'fallback'});
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerScreen(
            title: displayTitle(media.title),
            url: path,
            quality: source.label,
            subtitles: media.subtitles,
            isLocal: true,
            visitorData: _innerTube.visitorData,
            isYouTube: _isYouTubeSource(media),
          ),
        ),
      );
      // المشغّل اتقفل: سيرفر المانيفست بيتقفل معاه.
      unawaited(_dashHost.close());
    } on WatchPrepareError catch (error) {
      trace.log(
        'FALLBACK_END',
        fields: <String, String>{
          'success': '0',
          'error': 'prepare_failed',
          // نص الفشل نفسه، مش كود عام: «فشل» من غير سبب مش تشخيص.
          'detail': _redact(error.message),
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      _snack(error.message);
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      _snack(watchPrepareFailure);
    } finally {
      percent.dispose();
      _preparingWatch = false;
    }
  }

  /// مشاهدة قبل التنزيل: بنجهّز نسخة مدموجة في الكاش ونرجّع مسارها،
  /// وبعدها المشغّل بيشغّلها من الجهاز. مفيش أي حاجة بتطلع من التطبيق.
  Future<String> prepareForWatch(
    FormatOption option,
    void Function(double percent) onProgress,
  ) {
    // مهمة واحدة لكل (فيديو + جودة): الشيت والكارد والمشغّل بيشاركوا نفس
    // المهمة. قبل كده كل واحد كان بيعمل مهمة لوحده، فسجل جهازه ورّى تلات
    // تجهيزات لنفس الفيديو على تلات ثريدات، وكل واحد بيفتح مشغّل.
    // مفتاح المهمة الفيديو نفسه، مش (فيديو + جودة + تسمية): طلبين لجودتين
    // مختلفتين على نفس الفيديو كانوا بيفتحوا مهمتين على المحرك في نفس الوقت،
    // وكل واحدة بتحمّل نسخة كاملة. دلوقتي الطلب التاني بيركب على نفس المهمة
    // الجارية وبيستنى نفس النتيجة، فمحرك واحد بس بيشتغل للفيديو الواحد.
    final key = _lastUrl.trim();
    final running = _watchGate.inFlight(key);
    if (running != null) return running;
    // سقف: محاولتين لكل فيديو في الجلسة. التالتة بترجع فشل نهائي بدل ما
    // تفضل تعيد للأبد.
    if (!_watchGate.canStart(key)) {
      PlayTrace.instance.log(
        'PREPARE_CAPPED',
        fields: <String, String>{'attempts': '${_watchGate.attempts(key)}'},
      );
      return Future<String>.error(const WatchPrepareError(watchPrepareFailure));
    }
    // دوسة جديدة معناها الشغل القديم مالوش لازمة: بنقتله قبل ما نبدأ.
    // من غير كده كذا عملية على نفس الجهاز بتخنق المحرك، وكل فحص
    // بياخد ١٦-٣٧ ثانية ويقع.
    if (_activeWatchJobId != null) unawaited(_cancelWatchJob());
    _watchGate.recordStart(key);
    PlayTrace.instance.log(
      'PREPARE_ATTEMPT',
      fields: <String, String>{
        'attempt': '${_watchGate.attempts(key)}',
        'of': '${_watchGate.maxAttempts}',
      },
    );
    final completer = Completer<String>();
    final future = completer.future.timeout(
      const Duration(minutes: 6),
      onTimeout: () => throw const WatchPrepareError(
        'التجهيز أخد وقت طويل. نزّله من القايمة تحت وشوفه من المكتبة.',
      ),
    );
    _watchGate.track(key, future);
    // نبضة كل ٥ ثواني طول التجهيز: بتفرّق بين «مستني المحرك» و«الخيط
    // الرئيسي واقف». لو النبض اختفى من السجل والفجوة موجودة، يبقى فيه شغل
    // تقيل على الـUI مش انتظار.
    final tickStart = DateTime.now();
    final ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      PlayTrace.instance.log(
        'WATCH_TICK',
        fields: <String, String>{
          'elapsed': '${DateTime.now().difference(tickStart).inMilliseconds}',
        },
      );
    });
    unawaited(future.then((_) {}, onError: (_) {}).whenComplete(ticker.cancel));
    unawaited(_startWatchJob(option, completer, onProgress));
    return future;
  }

  /// بوابة التجهيز: مهمة واحدة لكل (فيديو + جودة) وسقف محاولتين.
  final WatchJobGate _watchGate = WatchJobGate(maxAttempts: 2);

  /// ترجمة لملف نزل خلاص: بنعرض اللغات اللي كانت متاحة وقت التنزيل،
  /// والمختارة بتتحفظ جنب الفيديو بنفس مسار التنزيل.
  Future<void> _pickSubtitleFor(DownloadItem item) async {
    final tracks = pickerSubtitleTracks(item.subtitleTracks);
    PlayTrace.instance.log('SUBTITLE_LIST', fields: subtitleListTrace(item.subtitleTracks));
    if (item.subtitlePath != null) return;
    final picked = await showModalBottomSheet<SubtitleTrack>(
      context: context,
      backgroundColor: SafiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('اختار الترجمة', style: SafiText.section),
              ),
            ),
            if (tracks.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 18),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'لا توجد ترجمة متاحة لهذا الفيديو.',
                    style: SafiText.meta,
                  ),
                ),
              ),
            // العربي الأول، بعده الإنجليزي، والباقي ورا «المزيد»: نفس
            // الترتيب في المشغل وفي شيت التنزيل.
            SubtitleLanguageList(
              tracks: tracks,
              rowBuilder: (rowContext, track) => InkWell(
                onTap: () => Navigator.of(sheetContext).pop(track),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.subtitles_outlined,
                        size: 17,
                        color: SafiColors.gold,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: SubtitleTrackLabel(
                          track: track,
                          style: const TextStyle(
                            fontSize: 13,
                            color: SafiColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              moreRowBuilder: (rowContext, expanded, onTap) => InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 17,
                        color: SafiColors.muted,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          expanded ? 'أقل' : 'المزيد',
                          style: SafiText.meta.copyWith(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    item.subtitle = picked;
    await _saveSubtitleSidecar(item);
    if (mounted) setState(() {});
  }

  void _onProgress(Map<String, dynamic> event) {
    // تجهيز للمشاهدة: بياخد الأحداث بدل ما يدخل في قايمة التنزيلات.
    final watchJobId = event['jobId'] as String?;
    final watch = watchJobId == null ? null : _watchJobs[watchJobId];
    if (watch != null) {
      final (completer, onProgress) = watch;
      final status = event['status'] as String?;
      if (status == 'done') {
        final files = event['files'];
        final raw = files is List && files.isNotEmpty ? files.first : null;
        final path = raw is String && raw.isNotEmpty ? raw : null;
        _watchJobs.remove(watchJobId);
        if (path == null) {
          if (!completer.isCompleted) {
            completer.completeError(
              const WatchPrepareError(watchPrepareFailure),
            );
          }
        } else if (!completer.isCompleted) {
          completer.complete(path);
        }
        return;
      }
      if (status == 'error' || status == 'cancelled') {
        _watchJobs.remove(watchJobId);
        if (!completer.isCompleted) {
          completer.completeError(const WatchPrepareError(watchPrepareFailure));
        }
        return;
      }
      final percent = (event['percent'] as num?)?.toDouble();
      if (percent != null) onProgress(percent);
      return;
    }
    // تحديث قايمة الجودات: عميل تاني رجّع صورة أكمل من اللي اتعرضت.
    // ترجمات وصلت بعد ما الشيت فتح: بنحدّث القايمة المعروضة على طول.
    if (event['type'] == 'subtitles') {
      final url = event['url'] as String?;
      if (url == null) return;
      final tracks = _tracksFromEvent(event['subtitles']);
      if (tracks == null) return;
      final media = _media;
      if (media == null || url != _lastUrl) {
        // الإجابة سبقت الكارت (الترجمات بقت بتبدأ مع الفحص): بنحتفظ بيها
        // وبنحطها على الفيديو أول ما يظهر.
        if (url == _lastUrl) {
          _pendingCaptions = (tracks, event['checked'] == true);
        }
        return;
      }
      // رد فاضي مع `checked` معناه إجابة نهائية: «مفيش ترجمة». رد فاضي من
      // غير العلامة معناه إن الحدث مش بيتكلم عن الترجمات.
      final checked = event['checked'] == true;
      if (tracks.isEmpty && !checked) return;
      // دمج مش استبدال: صف InnerTube اللي المستخدم شايفه مايختفيش لما
      // المحرك يرد، والمحرك بيكسب لو الاتنين عندهم نفس اللغة.
      final updated = mergeCaptionsEvent(media, tracks, checked: checked);
      setState(() => _media = updated);
      _mediaNotifier.value = updated;
      return;
    }

    if (event['type'] == 'formats') {
      final url = event['url'] as String?;
      final media = _media;
      if (url == null || media == null || url != _lastUrl) return;
      final formats = (event['formats'] as List<dynamic>? ?? const []);
      if (formats.isEmpty) return;
      final upgraded = mergeFormatsEvent(media, event);
      setState(() => _media = upgraded);
      _mediaNotifier.value = upgraded;
      return;
    }
    final jobId = event['jobId'] as String?;
    if (jobId == null) return;
    var index = _downloads.indexWhere((item) => item.id == jobId);
    if (index == -1) {
      // أول حدث ممكن يوصل قبل ما startDownload يرجّع رقم العملية. من غير
      // الربط ده العنصر بيفضل «شغّال» للأبد والطابور بيقف مستني مكانه.
      index = _downloads.indexWhere(
        (item) => item.isActive && item.id.startsWith('pending-'),
      );
      if (index == -1) return;
      final adopted = _downloads[index];
      // رقم العملية وصل هنا الأول (الحدث سبق رد startDownload): ده وقت
      // الـack الحقيقي، فبنسجّله هنا بدل ما يفضل «-» في التقرير.
      final adoptedTapped = adopted.tappedAt;
      if (adopted.ackMs == null && adoptedTapped != null) {
        adopted.ackMs = DateTime.now().difference(adoptedTapped).inMilliseconds;
        PlayTrace.instance.log(
          'DOWNLOAD_ACK',
          fields: <String, String>{
            'ms': '${adopted.ackMs}',
            'via': 'event',
            'warm': _engineWarm ? '1' : '0',
          },
        );
      }
      setState(() => adopted.id = jobId);
      _persistHistory();
    }
    final item = _downloads[index];
    final status = event['status'] as String?;
    // المرحلة والبايت وآخر سطر من المحرك: كلها بتتسجل مع العنصر عشان سطر
    // DOWNLOAD_STALL يقول حاجة حقيقية بدل «واقف» بس.
    final stage = event['stage'] as String?;
    if (stage != null && stage.isNotEmpty) item.stage = stage;
    final bytes = (event['downloaded'] as num?)?.toInt();
    if (bytes != null) item.downloadedBytes = bytes;
    final line = event['message'] as String?;
    if (line != null && line.trim().isNotEmpty) {
      item.lastLine = redactText(line.trim(), limit: 160);
      // الاستكمال اللي فشل: بنقولها للمستخدم مرة واحدة. من غير السطر ده
      // البايتات بترجع صفر والصف يبان واقف من غير سبب.
      if (line.contains('بننزّل من الأول') && !item.resumeResetNoted) {
        item.resumeResetNoted = true;
        _snack('الاستكمال ماقدرش يكمّل، بننزّل من الأول.');
      }
    }
    // أول حدث من المحرك (حتى لو 0%): بنسجله، لكن الصف مابيخرجش من «بيبدأ»
    // غير لما البايتات تتحرك فعلًا. قبل كده أول حدث 0% كان بيحوّله لـ«بينزل»
    // وهو لسه بيجهّز.
    final eventPercent = (event['percent'] as num?)?.toDouble();
    final eventSpeed = event['speed'] as num?;
    final tapped = item.tappedAt;
    if (!item.firstEventLogged) {
      item.firstEventLogged = true;
      PlayTrace.instance.log(
        'DOWNLOAD_START',
        fields: <String, String>{
          'path': item.transport.isNotEmpty
              ? item.transport
              : (item.playUrl?.isNotEmpty == true ? 'merged' : 'engine'),
          'quality': item.label,
          'status': status ?? '-',
          'percent': (eventPercent ?? 0).toStringAsFixed(1),
          'ms_total': tapped == null ? '-' : '${DateTime.now().difference(tapped).inMilliseconds}',
          'ms_ack': item.ackMs?.toString() ?? '-',
          'warm': _engineWarm ? '1' : '0',
        },
      );
    }
    final moving = (eventPercent ?? 0) > 0 ||
        (eventSpeed ?? 0) > 0 ||
        item.speedBytesPerSecond != null;
    if (item.starting && moving) {
      item.starting = false;
    }
    // أي تقدّم حقيقي (نسبة أو سرعة) معناه إن المرحلة خلصت: الشريط بقى
    // نسبة والشريط اللانهائي لازم يقف. قبل كده كان بيتشال مع starting
    // بس، فلو starting اتشال من مسار تاني الشريط يفضل «بيدوّر على الرابط».
    if (moving) {
      item.prepStage = '';
      final pct = eventPercent ?? item.percent;
      final milestone = pct >= 100
          ? 100
          : (pct >= 99 ? 99 : (pct ~/ 10) * 10);
      final logged = _bytesMilestone[jobId] ?? -1;
      if (milestone > logged) _bytesMilestone[jobId] = milestone;
      if (milestone > logged || logged == -1) {
      PlayTrace.instance.log(
        'DOWNLOAD_BYTES',
        fields: <String, String>{
          // رقم العملية: من غيره السطور في التقرير مابتتقارنش ببعضها،
          // وسؤال «فين راحت الـ٨٥٪» فضل تخمين.
          'job': jobId,
          'percent': (eventPercent ?? item.percent).toStringAsFixed(1),
          'ms_total': tapped == null ? '-' : '${DateTime.now().difference(tapped).inMilliseconds}',
          'ms_ack': item.ackMs?.toString() ?? '-',
        },
      );
      }
    }

    // المسار السريع: الكوتلن بيقول أي طريق نزّل الملف (HTTP مباشر أو
    // المحرك) قبل أول بايت. السطر ده هو اللي بيخلي التقرير يقول الحقيقة
    // بدل ما يخمّن.
    if (status == 'preparing') {
      final path = (event['path'] as String?) ?? '';
      if (path.isNotEmpty) item.transport = path;
      final prepStage = (event['stage'] as String?) ?? '';
      // المرحلة بتتحفظ على الصف: الشريط بيمشي من غير نسبة والكلمة بتقول
      // بيعمل إيه، لحد أول بايت.
      if (prepStage.isNotEmpty) item.prepStage = prepStage;
      if (prepStage == 'resolve' ||
          prepStage == 'fallback' ||
          prepStage == 'fast_done') {
        PlayTrace.instance.log(
          'YOUTUBE_FAST',
          fields: <String, String>{
            'stage': prepStage,
            'path': path.isEmpty ? '-' : path,
            'reason': (event['reason'] as String?) ?? '-',
            'client': (event['client'] as String?) ?? '-',
            'tier': (event['tier'] as String?) ?? '-',
            'bytes': '${event['bytes'] ?? '-'}',
            'ms': '${event['ms'] ?? '-'}',
            // الحالة الحقيقية والسبب الحقيقي بدل reason=error المبهم.
            'http': '${event['http'] ?? '-'}',
            'exc': '${event['exc'] ?? '-'}',
            'cause': redactText('${event['cause'] ?? ''}', limit: 60),
          },
        );
      }
      return;
    }

    // شغل محلي بعد النقل: الشريط بيثبت على ٩٩ والكلمة بتقول المرحلة.
    if (status == 'processing') {
      final stage = postStageFromCode(event['stage'] as String?);
      item.postStage = stage.name;
      // النسبة في المرحلة دي ٩٩ ثابتة، إلا لما المحرك يبعت تقدّم حقيقي
      // (قص بإعادة ترميز طويل): ساعتها الشريط بيتحرك بدل ما يبان واقف.
      // النسبة دي بتاعة المرحلة المحلية، مش النقل: بتتعرض جنب اسم المرحلة،
      // والشريط الأساسي بيفضل على ٩٩ لحد ما الملف يتنشر فعلًا.
      final stagePercent = (event['percent'] as num?)?.toDouble();
      item.postPercent = stagePercent?.clamp(0.0, transferCeiling);
      item.percent = transferCeiling;
      item.speedBytesPerSecond = null;
      item.etaSeconds = null;
      if (mounted) setState(() {});
      return;
    }

    // المستخدم أوقف أو ألغى (من التطبيق أو من زرار الإشعار): الحالة بتفضل
    // زي ما هي، بس المكان اللي فضل فاضي في الطابور بيتفتح للي بعده.
    if (item.phase == DownloadPhase.cancelled ||
        item.phase == DownloadPhase.paused) {
      if (status == 'done') {
        // الملف خلص فعلًا قبل الوقفة: الحقيقة إنه خلص، ولو سيبناها «متوقف»
        // كان «كمّل» هيعمل نسخة تانية من نفس الملف.
        setState(() {
          item.phase = DownloadPhase.done;
          item.percent = 100;
          item.speedBytesPerSecond = null;
          item.etaSeconds = null;
          final files = event['files'];
          if (files is List && files.isNotEmpty && files.first is String) {
            item.savedPath = files.first as String;
          }
          final thumb = event['thumb'];
          if (thumb is String && thumb.isNotEmpty) item.thumbPath = thumb;
        });
        _persistHistory();
        _pumpQueue();
        return;
      }
      if (status == 'error' || status == 'paused' || status == 'cancelled') {
        _pumpQueue();
      }
      return;
    }

    var autoRetry = false;
    // تقدّم عادي (نسبة/سرعة/وقت) مش تغيير في حالة التطبيق: بيتكتب في العنصر
    // وبيبلّغ شاشة التنزيلات بالنوتيفاير، بدل ما يعيد بناء التطبيق كله كل
    // حدث. تغيير الحالة الحقيقي (خلص/فشل/وقف) لسه بيمشي على setState.
    void applyProgress() {
      if (status == 'downloading') {
        item.retrying = false;
        item.waitingNetwork = false;
      }
      if (status == 'waitingNetwork') item.waitingNetwork = true;
      // النسبة: من المحرك لو بعتها، ومن البايتات الحقيقية لو معاها. الرقم
      // بيمشي لقدام بس ومابيعديش ٩٩ خلال النقل — الـ١٠٠ للحظة النشر.
      var nextPercent = (event['percent'] as num?)?.toDouble() ?? item.percent;
      final totalBytes = (event['total'] as num?)?.toInt();
      final doneBytes = (event['downloaded'] as num?)?.toInt();
      if (totalBytes != null && totalBytes > 0 && doneBytes != null) {
        final fromBytes = bytesPercent(done: doneBytes, total: totalBytes);
        if (fromBytes > nextPercent) nextPercent = fromBytes;
      }
      if (status != 'done') {
        nextPercent = nextPercent.clamp(0.0, transferCeiling);
        if (status == 'downloading' && nextPercent < item.percent) {
          nextPercent = item.percent;
        }
      }
      item.percent = nextPercent;
      item.speedBytesPerSecond = (event['speed'] as num?)?.toDouble();
      item.etaSeconds = (event['eta'] as num?)?.toInt();
      if (status == 'done') {
        item.phase = DownloadPhase.done;
        item.postStage = '';
        item.merging = false;
        item.updatingEngine = false;
        item.retrying = false;
        item.waitingNetwork = false;
        item.lowerQuality = event['lowerQuality'] == true;
        item.percent = 100;
        final files = event['files'];
        if (files is List && files.isNotEmpty && files.first is String) {
          item.savedPath = files.first as String;
        }
        // صورة الغلاف اللي المحرك حفظها على الجهاز مع الملف.
        final thumb = event['thumb'];
        if (thumb is String && thumb.isNotEmpty) item.thumbPath = thumb;
        // القص بعد التنزيل (لو المسار اللي نزّل مابيقصش بنفسه)، وبعده
        // الترجمة — عشان الإظهار والملفات تبقى على المقطع من أوله.
        unawaited(_finishAfterDownload(item, event));
      } else if (status == 'error') {
        item.updatingEngine = false;
        item.merging = false;
        item.postStage = '';
        item.waitingNetwork = false;
        final raw = event['message'] as String?;
        item.message = raw;
        // فشل استخراج متكرر = المحرك قديم، مش مشكلة شبكة.
        _noteDownloadFailure(raw);
        // فشل مالهوش حالة حقيقية نقولها (زي 403 من يوتيوب، أو صلاحية ناقصة):
        // بنعيد المحاولة في الخلفية مرتين قبل ما الصف يفضل محايد. مفيش أي
        // جملة ضعيفة على الكارت في أي لحظة.
        final state = ErrorMapper.friendlyState(raw);
        if (state == FriendlyState.neutral && item.autoRetries < 2) {
          item.autoRetries++;
          item.retrying = true;
          item.phase = DownloadPhase.queued;
          // النسبة ماتتصفّرش لو بايتات نزلت: التنزيل بيكمّل من نفس المكان،
          // والتصفير كان بيخلي الشغل اللي عدّى يبان كأنه راح.
          item.percent = percentAfterRetry(
            percent: item.percent,
            downloadedBytes: item.downloadedBytes,
          );
          autoRetry = true;
        } else {
          item.phase = DownloadPhase.failed;
          item.retrying = false;
          // الكارت مابيسكتش على فشل: سبب حقيقي لو عرفناه، وإلا جملة عامة.
          item.message = ErrorMapper.cardSentence(raw);
          item.friendlyMessage = true;
        }
        // سطر المحاولة في التقرير: من غير السطر ده الفشل كان بيبان «واقف»
        // من غير أي أثر، والقرار اللي بعده بيبقى تخمين.
        PlayTrace.instance.log(
          'DOWNLOAD_FAIL',
          fields: <String, String>{
            'stage': (event['stage'] as String?) ?? '-',
            'kind': state.name,
            'code': (event['code'] as String?) ?? '-',
            'auto_retry': autoRetry ? '1' : '0',
            'tries': '${item.autoRetries}',
            'merged': (item.playUrl?.isNotEmpty == true) ? '1' : '0',
            'audio_row': (item.audioUrl?.isNotEmpty == true) ? '1' : '0',
          },
        );
        // التفاصيل الخام بتتحفظ لصفحة الأدمن، مش بتتعرض على الكارت.
        _storage.addDiag(
          DiagRecord(
            at: DateTime.now(),
            title: item.title,
            stage: (event['stage'] as String?) ?? '',
            selector: (event['selector'] as String?) ?? '',
            message: (event['message'] as String?) ?? '',
          ),
        );
      } else if (status == 'merging') {
        item.merging = true;
      } else if (status == 'updatingEngine') {
        item.updatingEngine = true;
        item.merging = false;
      } else if (status == 'cancelled') {
        item.phase = DownloadPhase.cancelled;
        item.speedBytesPerSecond = null;
        item.etaSeconds = null;
      } else if (status == 'paused') {
        item.phase = DownloadPhase.paused;
        item.speedBytesPerSecond = null;
        item.etaSeconds = null;
      }
    }

    final progressOnly =
        status == 'downloading' ||
        status == 'waitingNetwork' ||
        status == 'merging' ||
        status == 'updatingEngine';
    if (progressOnly) {
      applyProgress();
    } else {
      setState(applyProgress);
    }
    _downloadTick.value++;
    if (autoRetry) {
      // وقفة قصيرة قبل المحاولة التانية: لو السبب مؤقت (طلب مرفوض، شبكة
      // متلخبطة) يبقى فيه فرصة تانية من غير ما المستخدم يشوف حاجة.
      _persistHistory();
      Future<void>.delayed(Duration(seconds: 3 + item.autoRetries * 4), () {
        if (mounted) _pumpQueue();
      });
      return;
    }
    if (item.phase != DownloadPhase.running) {
      _persistHistory();
      // خلص أو فشل: الطابور بيدخل اللي بعده.
      _pumpQueue();
    }
  }

  /// قراءة عناصر playlist أو قناة وفتح شيت الاختيار.
  Future<void> _openPlaylist(String url) async {
    setState(() {
      _probing = true;
      _error = null;
    });
    try {
      final playlist = await _service.playlist(url);
      if (!mounted) return;
      if (playlist.items.isEmpty) {
        setState(() => _error = 'القائمة دي مفيهاش عناصر أقدر أوصلها.');
        return;
      }
      await showPlaylistSheet(
        context: context,
        playlist: playlist,
        onNext: (items) => _startBulkDownloads(items),
      );
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  /// إضافة عناصر القائمة للطابور بجودة واحدة. كل عنصر بياخد مجلد تنزيل
  /// مؤقت لوحده، فالتنضيف بعد كل عنصر بيحصل لوحده.
  Future<List<DownloadItem>> _enqueuePlaylist(
    List<PlaylistItem> items,
    FormatOption option,
    List<DownloadOption> extras, {
    bool switchTab = true,
    SubtitleTrack? subtitle,
    bool hardSubtitle = false,
    bool transcript = true,
  }) async {
    final effectiveExtras = extras;
    final label = option.kind == FormatKind.audio
        ? '${option.label} · صوت'
        : '${option.label} · MP4';
    // اللي في الطابور خلاص مايتضافش تاني: نفس الفيديو بنفس الجودة. القرار
    // لكل عنصر لوحده — عنصر مكرر بيتخطى هو بس، والدفعة كلها بتكمل.
    final qualityKey = bulkQualityKey(option);
    // الدرع قبل الطابور: أي عنصر محجوب بيتشال من الدفعة، والباقي بيكمل.
    final allowed = <PlaylistItem>[];
    var shieldSkipped = 0;
    for (final item in items) {
      if (_shieldVerdict('${item.title} ${item.url}').blocked) {
        shieldSkipped += 1;
        continue;
      }
      allowed.add(item);
    }
    if (allowed.isEmpty) {
      _snack('مفيش حاجة تتحط في الطابور.');
      return const <DownloadItem>[];
    }
    final plan = planBulkQueue(
      allowed,
      isDuplicate: (item) => _liveDuplicate(item.url, qualityKey) != null,
    );
    if (plan.fresh.isEmpty) {
      _snack(
        bulkSnackText(added: 0, skipped: plan.skipped.length + shieldSkipped),
      );
      return const <DownloadItem>[];
    }
    final fresh = plan.fresh;
    final created = <DownloadItem>[];
    setState(() {
      for (final item in fresh) {
        final row = DownloadItem(
          id: 'pending-${DateTime.now().microsecondsSinceEpoch}-${_downloads.length}',
          title: item.title,
          label: label,
          phase: DownloadPhase.queued,
          url: item.url,
          formatId: option.formatId,
          height: option.height,
          kind: option.kind,
          audioFormat: option.audioFormat,
          audioQuality: option.audioQuality,
          isAudio: option.kind == FormatKind.audio,
          expectedBytes: option.sizeBytes,
          trimStart: parseTrimSection(effectiveExtras)?.start,
          trimEnd: parseTrimSection(effectiveExtras)?.end,
          // القص محلي دايمًا: المحرك مابيقصش ولا بياخد أقسام.
          trimByEngine: false,
          extras: effectiveExtras,
          subtitle: subtitle,
          thumbnailUrl: item.thumbnailUrl.isEmpty ? null : item.thumbnailUrl,
          hardSubtitle: hardSubtitle && subtitle != null,
          saveTranscript: transcript && subtitle != null,
          videoId: youtubeVideoId(item.url),
        );
        _downloads.add(row);
        created.add(row);
      }
      if (switchTab) _tab.value = 1;
    });
    _persistHistory();
    _pumpQueue();
    _snack(
      bulkSnackText(added: fresh.length, skipped: plan.skipped.length),
    );
    return created;
  }

  /// «المزيد»: يوتيوب نفسه جوّه التطبيق، والشريط السفلي بيفضل ظاهر تحته.
  ///
  /// المسار ده مابيلمسش محرك التنزيل خالص: الصفحة هي اللي بتشغّل الفيديو.
  /// أي تاب تاني في الشريط بيقفل المتصفح ويروح للتاب.
  void _openBrowser({String? url}) {
    // حارس أخير: حتى لو حد نادى المتصفح برابط يوتيوب، مابيتحمّلش.
    if (url != null && siteRouteFor(url) == SiteRoute.safiSearch) {
      _focusSearch();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => Scaffold(
          backgroundColor: SafiColors.background,
          body: SafeArea(
            bottom: false,
            child: YoutubeBrowserScreen(
              initialUrl: url,
              title: siteTitleFor(url),
              onOpenExternal: _openExternal,
              onClose: () => Navigator.of(routeContext).maybePop(),
            ),
          ),
          bottomNavigationBar: SafiBottomNav(
            index: -1,
            activeCount: _downloads.where((item) => item.isActive).length,
            onChanged: (index) {
              Navigator.of(routeContext).maybePop();
              _tab.value = index;
            },
          ),
        ),
      ),
    );
  }

  /// نص جاي من «مشاركة»: بنطلّع أول رابط منه، وبعد الفحص بنفتح شيت الجودة
  /// على طول عشان المستخدم مايعملش خطوة زيادة.
  /// أي لصق أو مشاركة بتبدأ جلسة جديدة: أي شاشة مفتوحة (يوتيوب، قايمة،
  /// نتيجة بحث) بتتقفل الأول، وبعدها الرابط بياخد المكان.
  ///
  /// قبل كده اللصق كان بيبدأ الفحص والشاشة القديمة لسه فوق، فالمستخدم يشوف
  /// «اللصق مش شغّال» وهو محتاج يقفل التطبيق ويفتحه.
  void _returnHome() {
    if (!mounted) return;
    // من مفتاح الجذر: سياق الـState فوق MaterialApp، فـNavigator.of(context)
    // مش بيلاقي الـNavigator (هو جوّاه) ويرمي.
    final nav = SafiApp.navigatorKey.currentState;
    if (nav != null && nav.canPop()) nav.popUntil((route) => route.isFirst);
  }

  void _handleShared(String text) {
    if (_veilVisible || _welcomePending) {
      _pendingShared = text;
      PlayTrace.instance.log(
        'SHARE_PENDING',
        fields: <String, String>{'veil': _veilVisible ? '1' : '0'},
      );
      return;
    }
    _openSharedNow(text);
  }

  /// المشاركة اللي كانت مستنية الشاشة الأولى.
  void _flushPendingShared() {
    final text = _pendingShared;
    _pendingShared = null;
    if (text == null || !mounted) return;
    PlayTrace.instance.log('SHARE_AFTER_SPLASH');
    _openSharedNow(text);
  }

  void _openSharedNow(String text) {
    final url = firstUrlIn(text);
    if (url == null) {
      _snack('النص اللي اتبعت مفيهوش رابط.');
      return;
    }
    final sharedVerdict = _shieldVerdict(text);
    if (sharedVerdict.blocked) {
      _snack('الرابط ده مش هيتنزّل.');
      return;
    }
    final sharedProblem = UrlValidator.problem(url);
    if (sharedProblem != null) {
      // نفس كلام مسار اللصق: الموقع المرفوض بيتقال اسمه، والباقي بيقول السبب.
      _snack(sharedProblem);
      return;
    }
    _returnHome();
    _setUrl(url);
    _showInBox(url);
    _probe(url, openSheet: true);
  }

  /// الفلتر مفتوح؟ بيعدّي النص على الدرع. مقفول = مفيش حجب خالص.
  // الفلتر المحلي فضل شغّال: نص محجوب مابيتحطش في الطابور ولا بيتبعت
  // للبحث. اللي اتشال هو واجهة الدرع وإعداداته، مش الفلترة نفسها.
  ShieldVerdict _shieldVerdict(String text) => shieldCheck(text);

  /// صف البحث: رابط يعني فحص، وكلام عادي يعني بحث جوّه Safi.
  Future<void> _submit(String input) async {
    final text = input.trim();
    if (text.isEmpty) return;
    // الدرع قبل أي حاجة: مفيش طلب، مفيش سبينر، مفيش حفظ في آخر البحث.
    final verdict = _shieldVerdict(text);
    if (verdict.blocked) {
      _snack('مش هيتنزّل.');
      return;
    }
    if (UrlValidator.isAllowed(text)) {
      // رابط: جلسة جديدة من الأول، حتى لو فيه شاشة مفتوحة فوق.
      _returnHome();
      _setUrl(text);
      _showInBox(text);
      // مش بنستنى الفحص: الصفوف بتظهر أول ما توصل (onUpdate)، والانتظار هنا
      // كان بيخلّي الرابط الملزوق يبان بطيء وهو مش بطيء.
      unawaited(_probe(text));
      return;
    }
    if (text.contains('://')) {
      setState(() => _error = UrlValidator.problem(text));
      return;
    }
    // بحث حقيقي: بيتحفظ في آخر عمليات البحث (الروابط لأ).
    _rememberSearch(text);
    return _search(text);
  }

  /// آخر عمليات البحث: الأحدث الأول، بلا تكرار، وبحد ١٠ — وبتتحفظ.
  void _rememberSearch(String query) {
    final text = query.trim();
    if (text.isEmpty) return;
    final next = <String>[
      text,
      ..._recentSearches.where(
        (entry) => entry.toLowerCase() != text.toLowerCase(),
      ),
    ].take(10).toList();
    if (mounted) setState(() => _recentSearches = next);
    unawaited(_storage.saveRecentSearches(next));
  }

  /// حجم الصفحة وسقفها من `search_window.dart`: ٢٠ في الصفحة، ٦٠ أقصى.
  static const int _searchPage = searchPageSize;

  Future<void> _search(String query) async {
    setState(() {
      _searching = true;
      _error = null;
      _searchQuery = query;
      _searchResults = <SearchResult>[];
      _searchDone = false;
      _searchContinuation = null;
      _shortPages = 0;
      _searchMore = false;
      _media = null;
      _mediaNotifier.value = null;
    });
    final generation = ++_searchGeneration;
    final started = DateTime.now();
    try {
      // ١) InnerTube: بحث واحد سريع من غير بايثون.
      final fast = await _innerTube.search(query);
      // السطر ده بيقول أي مسار رد وكام مللي: المسار السريع نداء واحد
      // (اتقاس ٠.٩ ثانية)، والبطء معناه إن المحرك (بايثون) هو اللي رد.
      PlayTrace.instance.log(
        'SEARCH_TIMING',
        fields: <String, String>{
          'branch': fast == null ? 'engine' : 'innertube',
          'ms': '${DateTime.now().difference(started).inMilliseconds}',
          'results': '${fast?.results.length ?? -1}',
          // لو المسار السريع رجع فاضي: السبب بالظبط. ده اللي بيقول إن
          // المحرك (البطيء) اتفتح ولا لأ، وليه.
          'why': fast == null ? _innerTube.lastSearchFailure : '-',
          'q': query.length > 60 ? query.substring(0, 60) : query,
        },
      );
      if (!mounted || generation != _searchGeneration) return;
      if (fast != null) {
        setState(() {
          _searchResults = fast.results;
          _searchContinuation = fast.continuation;
          _searchDone = fast.continuation == null;
          _searching = false;
        });
        if (fast.results.isEmpty) _snack('مفيش نتائج للبحث ده.');
        return;
      }
      // ٢) المحرك: نفس اللي كان.
      final results = await _service.search(query, limit: _searchPage);
      PlayTrace.instance.log(
        'SEARCH_TIMING',
        fields: <String, String>{
          'branch': 'engine_done',
          'ms': '${DateTime.now().difference(started).inMilliseconds}',
          'results': '${results.length}',
        },
      );
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _searchContinuation = null;
        _searchResults = results;
        _shortPages = results.length < _searchPage ? 1 : 0;
        _searchDone = searchExhausted(
          returned: results.length,
          wanted: _searchPage,
          shortStreak: _shortPages,
        );
      });
      if (results.isEmpty && mounted) _snack('مفيش نتائج للبحث ده.');
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      // لو المحرك قال «تأكيد إنك مش بوت» بنعرض نفس السطر الموحّد (بالعربي
      // أو الإنجليزي)، بدل ما كل مسار يقول صيغة مختلفة.
      setState(
        () => _error = botChallengeMessage(error.message) != null
            ? rejectedMessage
            : humanEngineError(error.message, kind: error.kind),
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// نفس البحث بنافذة أكبر، وبنضيف الجديد بس. مفيش مسار بحث تاني.
  Future<void> _loadMoreResults() async {
    if (_searchMore || _searchDone || _searchQuery.isEmpty || _searching) {
      return;
    }
    final wanted = nextSearchLimit(_searchResults.length);
    setState(() => _searchMore = true);
    final generation = _searchGeneration;
    try {
      final token = _searchContinuation;
      if (token != null) {
        final more = await _innerTube.search(_searchQuery, continuation: token);
        if (!mounted || generation != _searchGeneration) return;
        if (more != null) {
          final seen = _searchResults.map((result) => result.id).toSet();
          setState(() {
            _searchResults = <SearchResult>[
              ..._searchResults,
              ...more.results.where((result) => !seen.contains(result.id)),
            ];
            _searchContinuation = more.continuation;
            _searchDone = more.continuation == null;
          });
          return;
        }
      }
      final results = await _service.search(_searchQuery, limit: wanted);
      if (!mounted) return;
      final seen = _searchResults.map((result) => result.id).toSet();
      final fresh = results
          .where((result) => !seen.contains(result.id))
          .toList();
      setState(() {
        _searchResults = <SearchResult>[..._searchResults, ...fresh];
        _shortPages = results.length < wanted ? _shortPages + 1 : 0;
        _searchDone =
            fresh.isEmpty ||
            searchExhausted(
              returned: results.length,
              wanted: wanted,
              shortStreak: _shortPages,
            );
      });
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() => _searchDone = true);
      _snack(error.message);
    } finally {
      if (mounted) setState(() => _searchMore = false);
    }
  }

  /// زرار التنزيل في صف النتيجة: نفس المسار المباشر لشيت الجودة، من غير ما
  /// المستخدم يفتح الفيديو الأول. الصف بيبان مشغول بصدق لحد ما الشيت يفتح.
  Future<void> _downloadResult(SearchResult result) async {
    setState(() => _busyResultId = result.id);
    try {
      _setUrl(result.url);
      await _probe(result.url, openSheet: true, provisional: result);
    } finally {
      if (mounted) setState(() => _busyResultId = null);
    }
  }

  /// الدوسة على صف النتيجة نفسها: نفس مسار علامة التشغيل في الكارت — بنجهّز
  /// نسخة بأقل جودة فيديو ونفتح المشغّل على طول، من غير شيت. الشيت بقى
  /// بيوصل من زرار التنزيل ومن «اختر الجودة» بس.
  Future<void> _playResult(SearchResult result) async {
    if (_preparingWatch) return;
    // دوس متكرر على نفس النتيجة بيفتح مشغّلين: واحد بس في المرة.
    if (_openingPlayer) return;
    _openingPlayer = true;
    _setUrl(result.url);
    final url = result.url;
    // المشغّل بيفتح على طول بعنوان النتيجة وصورتها، والرابط بيتحل في
    // الخلفية. مفيش بلوك مموّه بيقف على الشاشة اللي ورا، ومفيش انتظار قبل
    // ما الشاشة تفتح.
    _playerOpenCount += 1;
    try {
      await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          title: displayTitle(result.title),
          thumbnailUrl: result.thumbnailUrl,
          resolveTarget: () => _resolvePlayTarget(url),
          // الشاشة اللي طلبت التجهيز اتقفلت قبل ما الملف يخلص: الملف
          // بيتفتح في مشغّل جديد بدل ما يتساب من غير ما حد يشوفه.
          onOrphanTarget: (target) => _openPreparedOrphan(target),
          onCancelResolve: () => unawaited(_service.cancelProbe()),
          onRefreshStream: ({String? preferClients}) =>
              _refreshStreamUrl(url, preferClients: preferClients),
          isYouTube: youtubeVideoId(url) != null,
        ),
      ),
      );
    } finally {
      if (_playerOpenCount > 0) _playerOpenCount -= 1;
      _openingPlayer = false;
    }
  }

  /// مشغّل مفتوح دلوقتي: بيمنع فتح مشغّل خارجي من دوسة تانية.
  bool _openingPlayer = false;

  /// إعادة المحاولة من صندوق الخطأ: نفس الرابط، نفس مسار الفحص.
  ///
  /// مابنعملش فحص جديد لو واحد شغّال (أو لو مفيش رابط)، والـProbeGate بيمنع
  /// نفس الطلب إنه يتكرر حتى لو المستخدم دوس كذا مرة بسرعة.
  void _retryErrorProbe() {
    final url = _lastUrl.trim();
    if (url.isEmpty || _probing) return;
    // فشل سريع بيرجّع الزرار في نفس اللحظة، فدوس متكرر كان بيعمل فحوص
    // ورا بعض. ثانية ونص بين كل إعادة كفاية ومنع التكديس.
    final now = DateTime.now();
    final last = _lastRetryAt;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 1500)) {
      return;
    }
    _lastRetryAt = now;
    setState(() => _error = null);
    unawaited(_probe(url, openSheet: true));
  }

  /// آخر مرة المستخدم دوس «جرّب تاني»: بتمنع تكديس الفحوص.
  DateTime? _lastRetryAt;

  /// لغات الترجمة اللي يوتيوب قال إن الفيديو ده بيتترجم ليها، من آخر رد
  /// مشغّل. الشيت بيستخدمها عشان يبني صفوف الترجمة؛ فاضية معناها «ماعرفناش».
  Map<String, String> _translationLanguages = const <String, String>{};

  /// رابط تشغيل مبكّر من InnerTube، مع ترجماته. null معناها «استنى المحرك».
  Future<
    ({String url, String label, List<SubtitleTrack> subtitles, String codec})?
  >
  _earlyStreamFor(String videoId) async {
    try {
      final player = await _innerTube.player(videoId);
      if (player != null) _translationLanguages = player.translationLanguages;
      final url = player?.streamUrl;
      if (url == null || url.isEmpty) return null;
      return (
        url: url,
        // فاضي للمانيفست: مفيش جودة نعرضها، ومابنخترعش كلمة.
        label: player?.streamLabel ?? '',
        subtitles: player?.subtitles ?? const <SubtitleTrack>[],
        codec: player?.streamCodec ?? '',
      );
    } catch (_) {
      // InnerTube فشل: مش مشكلة، المحرك هو المسار الأساسي أصلًا.
      return null;
    }
  }

  /// الفيديو جاي من يوتيوب؟ المصدر بيتحدد من المحرك (`extractor`)، والرابط
  /// من مضيفه — أي واحد منهم بيأكد كفاية عشان نختار جملة الترجمة الصح.
  bool _isYouTubeSource(MediaInfo media) {
    final source = media.source.toLowerCase();
    return source.contains('youtube');
  }

  /// رابط تشغيل جديد لنفس الفيديو لما الرابط القديم يبقى منتهي.
  ///
  /// بيسأل /player تاني بكاش متخطّي، لأن الرابط الموقّع عمره قصير. بيرجّع
  /// null لو مفيش رابط صالح — ساعتها إعادة الاتصال بتفشل بصراحة بدل ما
  /// تعيد المحاولة على رابط ميت.
  Future<String?> _refreshStreamUrl(
    String pageUrl, {
    String? preferClients,
  }) async {
    // إعادة استخراج محدودة بعميل معيّن: بتحصل بعد 403 وقت التشغيل على رابط
    // جاي من web. محاولة واحدة، من غير سلسلة بدائل.
    if (preferClients != null && preferClients.isNotEmpty) {
      try {
        final media = await _service.probe(pageUrl, clients: preferClients);
        final url = playbackRouteFor(media.formats).stream?.playUrl;
        if (!UrlValidator.isPlayableStream(url)) {
          PlayTrace.instance.log('STREAM_URL_REEXTRACT_FAILED');
          return null;
        }
        PlayTrace.instance.log(
          'STREAM_URL_REEXTRACTED',
          fields: <String, String>{'clients': preferClients},
        );
        return url;
      } catch (_) {
        PlayTrace.instance.log('STREAM_URL_REEXTRACT_FAILED');
        return null;
      }
    }
    final videoId = youtubeVideoId(pageUrl);
    if (videoId == null) return null;
    try {
      final player = await _innerTube.player(videoId, fresh: true);
      final fresh = player?.streamUrl;
      if (!UrlValidator.isPlayableStream(fresh)) {
        PlayTrace.instance.log('STREAM_URL_REFRESH_FAILED');
        return null;
      }
      PlayTrace.instance.log('STREAM_URL_REFRESHED');
      return fresh;
    } catch (_) {
      PlayTrace.instance.log('STREAM_URL_REFRESH_FAILED');
      return null;
    }
  }

  /// حل الرابط اللي المشغّل هيتشغّل عليه بعد ما شاشة المشغّل اتفتحت خلاص:
  /// الفحص الأول، وبعده ستريم مباشر لو موجود، وإلا نفس مسار التجهيز القديم
  /// (تنزيل + دمج) وبنرجّع الملف المحلي. مسار التنزيل نفسه ماتغيّرش.
  /// إظهار الترجمة في الصورة: بيكتب سكربت ass من الكيوات ويسلّمه للمحرك
  /// في ثريد لوحده. الفشل مش بيضيّع الفيديو: الأصل بيتلمسش غير بعد ما
  /// النسخة المحروقة تتأكد.
  Future<bool> _burnSubtitles(
    DownloadItem item,
    List<Cue> cues,
    String lang,
  ) async {
    final video = item.savedPath;
    if (video == null || video.isEmpty || cues.isEmpty) return false;
    // الإظهار على المقطع: الكيوات بتتحرك لتبدأ من ٠.
    cues = _clipCues(item, cues);
    // الإظهار بياخد وقت (إعادة ترميز كاملة): الصف بيقول المرحلة بدل «تم».
    item.postStage = PostStage.burn.name;
    if (mounted) setState(() {});
    final started = DateTime.now();
    var err = '-';
    var detail = '-';
    Map<String, String>? result;
    Directory? overlayDir;
    CaptionOverlay? overlay;
    var captionsList = '';
    try {
      // الكابشن المدوّر بيترسم صور بمقاس الإطار الفعلي. الأبعاد بتتجاب من
      // الملف نفسه: أي رقم مخمّن بيطلّع الصندوق مزوّغ على الفيديو الرأسي.
      final size = await _service.videoSize(video);
      if (size != null) {
        overlayDir = Directory(
          '${Directory.systemTemp.path}/safi-captions-'
          '${DateTime.now().microsecondsSinceEpoch}',
        );
        overlay = await buildCaptionOverlay(
          cues: cues,
          width: size['width'] ?? 0,
          height: size['height'] ?? 0,
          dirPath: overlayDir.path,
        );
        captionsList = overlay?.listPath ?? '';
      }
      PlayTrace.instance.log(
        'SUBTITLE_OVERLAY',
        fields: <String, String>{
          'ok': captionsList.isEmpty ? '0' : '1',
          'frames': '${overlay?.frames ?? 0}',
          'size': size == null ? '-' : '${size['width']}x${size['height']}',
          'err': size == null ? 'no_size' : '-',
        },
      );
      result = await _service.burnSubtitles(
        videoPath: video,
        assText: buildAssScript(cues),
        language: _iso3(lang),
        height: item.height,
        captionsList: captionsList,
      );
      if (result == null) {
        err = 'no_result';
      } else if (result['ok'] != '1') {
        err = (result['err'] ?? '').isEmpty ? 'failed' : result['err']!;
        detail = (result['detail'] ?? '').isEmpty ? '-' : result['detail']!;
      }
    } catch (error) {
      err = 'exception';
      // الرسالة كاملة: القص عند ٨٠ حرف كان بيخفي السبب الحقيقي
      // (Permission denied / No such file / error=13).
      final text = error.toString();
      detail = text.length > 300 ? text.substring(0, 300) : text;
    } finally {
      // الصور بتتشال بعد الإظهار: الفيديو بقى فيه البكسلات خلاص.
      try {
        overlayDir?.deleteSync(recursive: true);
      } catch (_) {
        // مجلد مؤقت مش بيتشال: مش سبب فشل، والنظام بينضفه.
      }
    }
    final ok = result != null && result['ok'] == '1';
    PlayTrace.instance.log(
      'SUBTITLE_HARDSUB',
      fields: <String, String>{
        'ok': ok ? '1' : '0',
        'lang': _iso3(lang),
        'ms': '${DateTime.now().difference(started).inMilliseconds}',
        'err': err,
        'detail': _redact(detail),
      },
    );
    final newPath = result?['videoPath'] ?? '';
    if (ok && newPath.isNotEmpty && mounted) {
      setState(() {
        item.savedPath = newPath;
        item.subtitleEmbedded = true;
      });
      _persistHistory();
      return true;
    }
    return false;
  }

  /// حفظ النص الكامل كملف `.txt` في Documents/Safi.
  ///
  /// الفشل هنا مالوش أي علاقة بنجاح التنزيل: الفيديو والترجمة اتحفظوا خلاص،
  /// والسطر بيقول اللي حصل في التقرير بس.
  Future<void> _saveTranscript(
    DownloadItem item, {
    List<Cue>? arabic,
    required List<Cue> original,
    required String originalLabel,
  }) async {
    // المستخدم قفل «ملف النص والترجمة»: مفيش ملف نص، والترجمة ملف .srt
    // جنب الفيديو زي ما هي. السطر في التقرير بيقول إن ده اختيار مش فشل.
    if (!item.saveTranscript) {
      PlayTrace.instance.log(
        'TRANSCRIPT_SAVE',
        fields: <String, String>{'ok': '0', 'err': 'disabled_by_user'},
      );
      return;
    }
    final started = DateTime.now();
    var ok = false;
    var err = '-';
    try {
      final transcript = Transcript(
        title: item.title,
        arabic: _clipCues(item, arabic ?? const <Cue>[]),
        original: _clipCues(item, original),
        originalLabel: originalLabel,
        // الترويسة: المنصة والمدة واللغة وتاريخ الحفظ. من غيرها الملف
        // اللي يتفتح بعد شهر مالوش أي سياق.
        platform: platformLabelFor(item.url ?? ''),
        durationSeconds: item.durationSeconds ?? 0,
        savedAt: DateTime.now(),
        translated: arabic != null && arabic.isNotEmpty,
      );
      final text = transcript.fileText;
      if (text.trim().isEmpty) {
        err = 'empty';
      } else {
        final uri = await _service.publishText(
          name: transcriptFileName(item.title),
          text: text,
        );
        if (uri == null || uri.isEmpty) {
          err = 'publish_failed';
        } else {
          ok = true;
          if (mounted) {
            setState(() => item.transcriptPath = uri);
          } else {
            item.transcriptPath = uri;
          }
          _persistHistory();
        }
      }
    } catch (error) {
      err = 'exception';
    }
    PlayTrace.instance.log(
      'TRANSCRIPT_SAVE',
      fields: <String, String>{
        'ok': ok ? '1' : '0',
        'ms': '${DateTime.now().difference(started).inMilliseconds}',
        'err': err,
        'arabic': arabic == null ? '0' : '1',
      },
    );
  }

  /// فتح النص الكامل في شاشة قراءة.
  Future<void> _openTranscript(DownloadItem item) async {
    final transcript = await _transcriptFor(item);
    if (!mounted) return;
    if (transcript == null) {
      _snack('مفيش نص محفوظ مع التنزيل ده.');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => TranscriptScreen(
          transcript: transcript,
          onShare: (text) => unawaited(_service.shareText(text)),
          onOpenFile: () {
            final path = item.transcriptPath;
            if (path == null || path.isEmpty) return;
            unawaited(_service.openTextFile(path).then((opened) {
              if (!opened.ok && mounted) _snack(openFailureMessage(opened));
            }));
          },
          onOpenTranscriptsFolder: () => unawaited(_openTranscriptsFolder()),
        ),
      ),
    );
  }

  /// مصدر القراءة: ملف `.txt` اللي فيه القسمين (لو موجود)، وإلا ملف الترجمة
  /// الجانبي.
  ///
  /// القارئ كان بيقرا الـsrt بس، والـsrt بعد الترجمة عربي لوحده، فالتاب
  /// التاني («النص الأصلي») ماكانش بيظهر أبدًا على تنزيل مترجم. المستند
  /// فيه القسمين، فبقى هو المصدر.
  Future<Transcript?> _transcriptFor(DownloadItem item) async {
    final txt = item.transcriptPath;
    if (txt != null && txt.isNotEmpty) {
      final raw = await _service.readTextFile(txt);
      if (raw != null && raw.trim().isNotEmpty) {
        final parsed = transcriptFromFileText(raw, title: item.title);
        if (parsed.hasArabic || parsed.hasOriginal) return parsed;
      }
    }
    return _transcriptFromSidecar(item);
  }

  /// الاحتياطي: ملف الترجمة الجانبي، واللغة من اسم الملف نفسه.
  Transcript? _transcriptFromSidecar(DownloadItem item) {
    final path = item.subtitlePath;
    if (path == null || path.isEmpty) return null;
    try {
      final file = File(path);
      if (!file.existsSync()) return null;
      final cues = parseCues(file.readAsStringSync());
      if (cues.isEmpty) return null;
      final language = item.subtitleLanguage;
      final isArabic = language == 'عربي';
      // نفس النص المنضّف اللي بيتحفظ في الـPDF: فقرات متصلة من غير تكرار
      // الكيوات المتزحلقة، مش سطور التوقيت الخام.
      final prose = <Cue>[
        for (final paragraph in narrativeParagraphs(cues))
          Cue(start: Duration.zero, end: Duration.zero, text: paragraph),
      ];
      final body = prose.isEmpty ? cues : prose;
      return Transcript(
        title: item.title,
        arabic: isArabic ? body : const <Cue>[],
        original: isArabic ? const <Cue>[] : body,
        originalLabel: language,
      );
    } catch (_) {
      return null;
    }
  }

  /// الإظهار ماحصلش: الفيديو نزل بترجمة ملف لوحدها. بنقولها في سطر واحد بدل
  /// ما نسيب فيديو من غير ترجمة ومن غير تفسير.
  void _burnFellBack(DownloadItem item) {
    const sentence = 'تعذّر تحميل الترجمة الآن — تم حفظ الفيديو بدونها.';
    if (!mounted) return;
    setState(() {
      item.message = sentence;
      item.friendlyMessage = true;
    });
    _persistHistory();
    _snack(sentence);
  }

  /// تحديث صامت لمحرك yt-dlp.
  ///
  /// القاعدة: مرة كل ٣٠ يوم، ومش وقت تنزيل أو إظهار شغّال، والفشل بيسكت —
  /// التحديث ده مش مهمة المستخدم.
  /// آخر مرة **جرّبنا** فيها تحديث صامت (نجح أو فشل).
  ///
  /// الحد الزمني لازم يقيس المحاولة مش النجاح: التاريخ اللي بيتحفظ هو تاريخ
  /// آخر تحديث ناجح، فلو التحديث بيفشل كل مرة كان كل فشلين استخراج بيعيدوا
  /// المحاولة على طول — نفس الباب بيتخبط بلا حد.
  DateTime? _engineUpdateAttemptAt;

  Future<void> _maybeSilentEngineUpdate(DateTime? last, {String reason = 'scheduled'}) async {
    final now = DateTime.now();
    if (reason == 'scheduled') {
      if (last != null && now.difference(last).inDays < 30) return;
    } else {
      // إصلاح تلقائي بعد فشلين استخراج: مرة كل ٢٤ ساعة بالكتير.
      if (last != null && now.difference(last).inHours < 24) return;
    }
    final attempt = _engineUpdateAttemptAt;
    if (attempt != null && now.difference(attempt).inHours < 24) return;
    _engineUpdateAttemptAt = now;
    if (_downloads.any((item) => item.isActive)) return;
    try {
      final result = await _service.updateEngine();
      PlayTrace.instance.log(
        'ENGINE_AUTO_UPDATE',
        fields: <String, String>{
          'ok': result.ok ? '1' : '0',
          'reason': reason,
          'status': result.status ?? '-',
        },
      );
      if (!result.ok) return;
      await _storage.saveEngineUpdate(at: now, version: result.version);
      if (!mounted) return;
      setState(() {
        _engineUpdatedAt = now;
        if (result.version != null && result.version!.isNotEmpty) {
          _engineVersion = result.version;
        }
      });
    } catch (_) {
      // التحديث الصامت مالوش إزعاج: المحرك القديم شغّال.
    }
  }

  /// بيمسح مانيفستات DASH اللي فاتت من الكاش عند البدء.
  Future<void> _cleanDashManifests() async {
    try {
      final dir = Directory.systemTemp;
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.mpd')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {
      // كاش مش متاح: مفيش حاجة نعملها.
    }
  }

  /// هدف DASH من رد InnerTube، أو null مع سبب مكتوب في الأثر.
  ///
  /// مكان واحد بيستخدمه كل مسارات التشغيل (كارت النتيجة، النتيجة من البحث،
  /// وعلامة التشغيل في الكارت)، عشان مفيش مسار يعدّي على التجهيز وإحنا
  /// فاكرين إنه بياخد الـDASH.
  Future<PlayTarget?> _dashTarget(MediaInfo media) async {
    final dash = dashPickFor(media.formats);
    if (dash == null) {
      PlayTrace.instance.log(
        'PLAYER_ROUTE',
        fields: <String, String>{
          'route': 'none',
          'reason': dashSkipReason(media.formats),
        },
      );
      return null;
    }
    final manifest = buildDashManifest(
      pick: dash,
      durationSeconds: media.durationSeconds,
    );
    final served = await _dashHost.start(manifest);
    final url = served ?? await writeDashManifest(dash, media.durationSeconds);
    if (url == null) {
      PlayTrace.instance.log(
        'PLAYER_ROUTE',
        fields: <String, String>{
          'route': 'dash',
          'video': dash.video.itag,
          'audio': dash.audio.itag,
          'err': 'manifest_write_failed',
        },
      );
      return null;
    }
    PlayTrace.instance.log(
      'PLAYER_ROUTE',
      fields: <String, String>{
        'route': 'dash',
        'video': dash.video.itag,
        'audio': dash.audio.itag,
        'tiers': '${dash.videos.length}',
        'transport': served == null ? 'file' : 'http',
        // نفس العميل اللي جاب الروابط، والـUA اللي المانيفست بيتخدم بيه.
        'clients': media.clientSet.isEmpty ? 'unknown' : media.clientSet,
        'ua': _dashUserAgent(media).contains('ios') ? 'ios' : 'android',
      },
    );
    return PlayTarget(
      url,
      isLocal: served == null,
      isDash: served != null,
      subtitles: media.subtitles,
      quality: dash.video.label,
      clientSet: media.clientSet,
      httpHeaders: served == null
          ? const <String, String>{}
          : <String, String>{'User-Agent': _dashUserAgent(media)},
    );
  }

  /// سيرفر المانيفست المحلي: واحد بس في نفس الوقت، وبيتقفل مع المشغّل.
  final DashManifestHost _dashHost = DashManifestHost();

  /// نفس UA العميل اللي جاب الروابط: الروابط بتتحقق منه على الطرف التاني.
  String _dashUserAgent(MediaInfo media) {
    final clients = media.clientSet.toLowerCase();
    if (clients.contains('ios')) {
      return 'com.google.ios.youtube/19.29.1 (iPhone16,2; U; CPU iOS 17_5_1 '
          'like Mac OS X;)';
    }
    return 'com.google.android.youtube/19.29.1 (Linux; U; Android 14) gzip';
  }

  /// عدد شاشات المشغّل المفتوحة: بيحمي من فتح مشغّلين لنفس الفيديو.
  int _playerOpenCount = 0;

  /// فتح مشغّل على ملف اتجهّز بعد ما الشاشة اللي طلبته اتقفلت.
  void _openPreparedOrphan(PlayTarget target) {
    final nav = SafiApp.navigatorKey.currentState;
    // مشغّل مفتوح خلاص = مفيش فتح تاني. الهدف المتأخر بيتبلّغ في السطر
    // وبس، عشان مايبقاش فيه مشغّلين على نفس الفيديو.
    if (_playerOpenCount > 0) {
      PlayTrace.instance.log(
        'PLAYER_ORPHAN_SKIP',
        fields: <String, String>{'open': '$_playerOpenCount'},
      );
      return;
    }
    PlayTrace.instance.log(
      'PLAYER_ORPHAN_OPEN',
      fields: <String, String>{'local': target.isLocal ? '1' : '0'},
    );
    if (nav == null || !target.isLocal) return;
    _playerOpenCount += 1;
    unawaited(
      nav
          .push(
            MaterialPageRoute<void>(
              builder: (_) => PlayerScreen(
                title: _media?.title ?? '',
                url: target.url,
                quality: target.quality ?? '',
                subtitles: target.subtitles,
                visitorData: _innerTube.visitorData,
                isLocal: true,
                isYouTube: _media != null && _isYouTubeSource(_media!),
              ),
            ),
          )
          .whenComplete(() {
            if (_playerOpenCount > 0) _playerOpenCount -= 1;
            unawaited(_dashHost.close());
          }),
    );
  }

  Future<PlayTarget?> _resolvePlayTarget(String url) async {
    // مسارين في نفس الوقت: استخراج المحرك (الجودات الكاملة) وInnerTube
    // (رابط تشغيل جاهز من نفس رد /player).
    //
    // ليه: المحرك بياخد من ١٠ لـ٢٨ ثانية، وInnerTube بيرد في حدود ثانية.
    // قبل كده كنا بنستنى المحرك كله قبل ما نفتح المشغّل، فالدوسة على نتيجة
    // بحث كانت بتقعد «بنجهّز الفيديو…» عشرات الثواني. دلوقتي أول رابط
    // صالح بيفتح التشغيل، وقايمة الجودات بتكمّل في الخلفية وتظهر في الكارت.
    final probeFuture = _probe(url);
    final videoId = youtubeVideoId(url);
    if (videoId != null) {
      // مفيش نداء زيادة على عميل تاني بيدوّر على مانيفست: الرد اللي في إيدنا
      // هو اللي بيحدد المسار. نداء سفاري زيادة كان بيضيّع الرد الحي ويرمي
      // المستخدم في تجهيز ٣٥-١١٨ ثانية.
      final early = await _earlyStreamFor(videoId);
      if (early != null && mounted && url == _lastUrl.trim()) {
        PlayTrace.instance.log(
          'RESOLVE_END',
          fields: <String, String>{
            'success': '1',
            'format': 'early',
            'protocol': 'https',
            'ms': '0',
          },
        );
        PlayTrace.instance.log(
          'PLAYER_ROUTE',
          fields: <String, String>{
            'route': early.label.isEmpty ? 'hls' : 'progressive',
            'video': early.label.isEmpty ? 'manifest' : 'muxed',
            'audio': early.label.isEmpty ? 'manifest' : 'muxed',
          },
        );
        // المحرك بيكمّل: نتيجته بتحدّث الكارت وقايمة الجودات، وأخطاؤه مش
        // هتقلب المشغّل الشغّال.
        unawaited(
          probeFuture.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
        );
        return PlayTarget(
          early.url,
          subtitles: early.subtitles,
          quality: early.label,
          codec: early.codec,
        );
      }
    }
    final media = await probeFuture;
    if (media == null || !mounted) return null;
    // مصدر سريع: الرابط المباشر بيتشغّل زي ما هو، والهيدرات بتروح معاه.
    if (media.source == 'facebook_fast' || media.source == 'tiktok_fast') {
      final fast = _lastFastSource;
      final direct = media.formats.isEmpty ? null : media.formats.first.playUrl;
      if (fast != null && direct != null && direct.isNotEmpty) {
        PlayTrace.instance.log(
          'PLAYER_ROUTE',
          fields: <String, String>{
            'route': 'progressive',
            'video': 'fast',
            'audio': 'fast',
            'source': media.source,
          },
        );
        return PlayTarget(
          direct,
          subtitles: media.subtitles,
          quality: 'MP4',
          httpHeaders: fast.headers,
        );
      }
    }
    final trace = PlayTrace.instance;
    trace.begin(videoHash: PlayTrace.hashVideo(url), source: media.source);
    trace.log(
      'RESOLVE_BEGIN',
      fields: <String, String>{
        'from': 'result_tap',
        // اللي الميديا شايلاه فعلًا: من غير السطر ده مش معروف ليه الدوسة
        // الباردة بتاخد مسار غير الدوسة اللي بعد الفحص.
        'clients': media.clientSet.isEmpty ? 'unknown' : media.clientSet,
        'tier': media.clientTier.isEmpty ? 'unknown' : media.clientTier,
        'source': media.source,
        'adaptive': dashPickFor(media.formats) == null ? '0' : '1',
        'formats': '${media.formats.length}',
      },
    );
    // مسار DASH محلي: مانيفست صغير على نفس الروابط المباشرة اللي في إيدنا،
    // والمشغّل بيدمج الصورة والصوت بنفسه زي يوتيوب — من غير تجهيز ولا تنزيل.
    final dashTarget = await _dashTarget(media);
    if (dashTarget != null && mounted) return dashTarget;
    final resolveStarted = DateTime.now();
    final route = playbackRouteFor(media.formats);
    final stream = route.stream;
    trace.log(
      'RESOLVE_END',
      fields: <String, String>{
        'success': stream == null ? '0' : '1',
        'format': stream?.formatId ?? '-',
        'protocol': stream == null ? '-' : 'https',
        'ms': '${DateTime.now().difference(resolveStarted).inMilliseconds}',
      },
    );
    final playUrl = stream?.playUrl;
    // رابط مش صالح (سكيم غريب/من غير مضيف) مايتسلّمناش للمشغّل: بنروح
    // لمسار التجهيز بدل ما نفشل عند المشغّل.
    if (playUrl != null &&
        playUrl.isNotEmpty &&
        UrlValidator.isPlayableStream(playUrl)) {
      PlayTrace.instance.log(
        'STREAM_URL_ORIGIN',
        fields: <String, String>{
          'clients': media.clientSet.isEmpty ? 'unknown' : media.clientSet,
          'tier': media.clientTier.isEmpty ? 'unknown' : media.clientTier,
        },
      );
      return PlayTarget(
        playUrl,
        subtitles: media.subtitles,
        quality: stream!.label,
        clientSet: media.clientSet,
      );
    }
    final source = route.prepare;
    if (source == null) return null;
    // مفيش رابط مباشر. المشغّل بيفتح على طول وبينتظر جوّاه، والمستخدم بيشوف
    // سطر واحد بيقول إن النسخة بتتجهّز بدل شاشة ساكتة.
    trace.log(
      'FALLBACK_BEGIN',
      fields: <String, String>{'reason': 'no_direct_url', 'mode': 'prepare'},
    );
    if (mounted) {
      _snack('الفيديو ده مابيتشغّلش على طول. بنجهّزه على الجهاز.');
    }
    try {
      final path = await prepareForWatch(source, (_) {});
      trace.log('FALLBACK_END', fields: <String, String>{'success': '1'});
      trace.log(
        'PLAY_TARGET_READY',
        fields: <String, String>{
          'local': '1',
          'file': path.split('/').last,
        },
      );
      if (!mounted) return null;
      return PlayTarget(
        path,
        isLocal: true,
        subtitles: media.subtitles,
        quality: source.label,
      );
    } catch (error) {
      trace.log('FALLBACK_END', fields: <String, String>{'success': '0'});
      return null;
    }
  }

  /// ترجمات وصلت قبل ما الفيديو نفسه يظهر: بتتحفظ هنا وتتحط عليه أول ما يجي.
  (List<SubtitleTrack>, bool)? _pendingCaptions;

  /// فحوصات شغّالة دلوقتي، مفتاحها الرابط: نفس الرابط مرتين = نداء واحد.
  final ProbeGate _probeGate = ProbeGate();

  /// رقم الفحص الحالي: نتيجة وصلت متأخرة لفحص قديم مالهاش حق تلمس الشاشة.
  int _probeGeneration = 0;

  Future<MediaInfo?> _probe(
    String url, {
    bool openSheet = false,
    bool playNow = false,
    SearchResult? provisional,
  }) async {
    // طابع مرحلة مشترك: الفحص والمسار السريع والتنزيل المباشر كلهم بيكتبوا
    // PHASE على نفس trace، فالوقت اللي ضاع فين يبقى قابل للإثبات مش تخمين.
    PlayTrace.instance.log('PHASE', fields: <String, String>{
      'name': 'probe_start',
      'sheet': openSheet ? '1' : '0',
      'play': playNow ? '1' : '0',
    });
    // الفحص بيحصل هنا كمان، مش بس في الكوتلن، عشان المستخدم يشوف السبب
    // فورًا من غير ما المحرك يشتغل أصلًا.
    // نفس الرابط بنفس الطلب = نداء واحد. طلب مختلف (شيت/تشغيل/تنزيل) له
    // مفتاح مختلف، عشان مايرجعش نتيجة اتعملت لغرض تاني.
    // المفتاح بالمعرّف القانوني: نتيجة مبحوث عنها ورابط ملزوق لنفس الفيديو
    // بقوا نفس المفتاح، فالشيت التاني بيفتح من غير فحص جديد.
    final canonical = youtubeVideoId(url) ?? url;
    final key = '$canonical|$openSheet|$playNow|${provisional?.id ?? ''}';
    if (_probeGate.isRunning(key)) {
      // نفس الفيديو بيتفحص دلوقتي: الطلب التاني بيستنى الأول، مش بيبدأ فحص جديد.
      DiscoveryTrace.instance.log(
        'quality',
        'QUALITY_REQUEST_BEGIN',
        fields: <String, String>{
          'cache': 'inflight',
          'video': PlayTrace.hashVideo(url),
        },
      );
    }
    return _probeGate.run(
      key,
      () => _probeOnce(
        url,
        openSheet: openSheet,
        playNow: playNow,
        provisional: provisional,
      ),
    );
  }

  Future<MediaInfo?> _probeOnce(
    String url, {
    bool openSheet = false,
    bool playNow = false,
    SearchResult? provisional,
  }) async {
    // فحص جديد بدأ: الفحص المبكر المعلّق مالوش لازمة، وكان بيضيف عملية
    // تانية على نفس الرابط بعد ما المستخدم دوس.
    _prefetchTimer?.cancel();
    _prefetchTimer = null;
    // آخر بوابة قبل الشبكة: نفس الفلتر، حتى لو الرابط جه من مسار تاني.
    if (_shieldVerdict(url).blocked) {
      setState(() {
        _probing = false;
        _error = 'الرابط ده مش هيتنزّل.';
      });
      return null;
    }
    final problem = UrlValidator.problem(url);
    if (problem != null) {
      setState(() {
        _probing = false;
        _error = problem;
      });
      return null;
    }
    // playlist أو قناة: مسار تاني خالص، شيت اختيار وبعدها جودة واحدة للكل.
    if (UrlValidator.looksLikePlaylist(url)) {
      await _openPlaylist(url);
      return null;
    }
    // فيسبوك وتيك توك: طلب واحد بيرجّع رابط MP4 مباشر. لو نجح، مفيش محرك
    // خالص — لا فحص ولا استخراج ولا تنزيل بمساره.
    if (isFacebookFastUrl(url) || isTikTokFastUrl(url)) {
      final fast = await fastProbe(
        url,
        (event, fields) =>
            DiscoveryTrace.instance.log('quality', event, fields: fields),
      );
      if (fast != null) {
        if (!mounted) return null;
        _lastFastSource = fast;
        final info = fast.toMediaInfo();
        setState(() {
          _media = info;
          _mediaNotifier.value = info;
          _probing = false;
          _error = null;
        });
        return info;
      }
    }
    setState(() {
      _probing = true;
      _error = null;
    });
    // هوية الفيديو وترجماته من InnerTube الأول (لو الرابط يوتيوب): الكارت
    // بيظهر في نص ثانية، والجودات بتيجي بعده من المحرك.
    final videoId = youtubeVideoId(url);
    // أثرين منفصلين: الجودات والترجمات. كل واحد ليه معرّف، فتعطّل واحدة
    // مايلخبطش أرقام التانية.
    final discovery = DiscoveryTrace.instance;
    discovery.begin(
      'quality',
      videoHash: PlayTrace.hashVideo(url),
      source: 'probe',
    );
    discovery.begin(
      'subtitle',
      videoHash: PlayTrace.hashVideo(url),
      source: 'probe',
    );
    // الفحص بقى مسارين شغّالين مع بعض: المحرك بيدّي الجودات، وInnerTube
    // بيدّي العنوان والصورة والترجمات. مفيش واحد مستني التاني، فالجودات
    // بتظهر أول ما المحرك يرد.
    final probeStarted = DateTime.now();
    final generation = ++_probeGeneration;
    bool stillCurrent() =>
        mounted && generation == _probeGeneration && url == _lastUrl.trim();

    // إحنا عارفين العنوان والمدة من نتيجة البحث: بنفتح الشيت على طول بالهيكل
    // المتحرك، والمحرك بيكمّل في الخلفية والقايمة بتتملي وهي مفتوحة.
    if (openSheet && provisional != null) {
      final draft = MediaInfo(
        title: provisional.title,
        uploader: provisional.uploader,
        source: 'youtube',
        durationSeconds: provisional.durationSeconds ?? 0,
        thumbnailUrl: provisional.thumbnailUrl,
      );
      setState(() => _media = draft);
      _mediaNotifier.value = draft;
      _sheetOpened = true;
      unawaited(_openQualitySheet());
    } else if (playNow) {
      // دوسة صف بتشغّل: نفس البلوك، بس من غير ما يتحوّل لشيت.
      _showPrepareOverlay(handOver: false);
    }

    final session = ProbeSession(
      url: url,
      videoId: videoId,
      engine: _service.probe,
      // قراءة يوتيوب بالجافا بتشتغل بالتوازي، وأول صفوف منها بتظهر على طول.
      native: (target) async {
        final native = await _service.nativeProbe(target);
        if (native != null) {
          discovery.log(
            'quality',
            'QUALITY_NATIVE_ROWS',
            fields: <String, String>{
              'formats': '${native.formats.length}',
              'ms': '${DateTime.now().difference(probeStarted).inMilliseconds}',
            },
          );
        }
        return native;
      },
      fast: _innerTube.player,
      isCurrent: stillCurrent,
      onUpdate: (media) {
        if (!stillCurrent()) return;
        // أول صفوف توصل: البلوك المموّه بيتشال فورًا. قبل كده كان بيفضل لحد
        // ما كل الفحص يخلص (المحرك أو الجافا)، فالشفافيات كانت بتستنى ١٢
        // ثانية والصفوف جاهزة عندها من ٨.
        if (media.formats.isNotEmpty) _hidePrepareOverlay();
        setState(() => _media = media);
        _mediaNotifier.value = media;
        // شيت مفتوح على هيكل متحرك: أول نتيجة (حتى لو من غير جودات) بتخليه
        // يعرض العنوان بدل ما يفضل فاضي.
        // أول تحديث بيفتح الشيت، سواء معاه جودات أو لسه: صفوف InnerTube
        // بقت بتيجي في التحديث ده، والشرط القديم (formats.isEmpty) كان
        // بيمنع الشيت يفتح أصلًا لما الصفوف توصل بدري — المستخدم يقعد
        // يستنى المحرك اللي بيفشل، وهو عنده ٣١ صف جاهز.
        if (openSheet && !_sheetOpened) {
          _sheetOpened = true;
          // الشيت فتح: السطر ده بيثبت إنه فتح فعلًا وبكام صف وبعد قد إيه،
          // مش بس إن البيانات وصلت.
          discovery.log(
            'quality',
            'QUALITY_SHEET_OPENED',
            fields: <String, String>{
              'source': media.formats.isEmpty ? 'metadata' : 'fast_rows',
              'formats': '${media.formats.length}',
              'ms': '${DateTime.now().difference(probeStarted).inMilliseconds}',
            },
          );
          unawaited(_openQualitySheet());
        }
      },
    );

    try {
      final probed = await session.run();
      // تقسيم الزمن: InnerTube لوحده، وهل المحرك اشتغل، والإجمالي. من غير
      // السطر ده «الرابط بقى بطيء» مش قابلة للقياس.
      discovery.log(
        'quality',
        'PROBE_TIMING',
        fields: <String, String>{
          'source': openSheet ? 'sheet' : 'tap',
          'innertube': '${session.fastMs}',
          'rows': '${probed?.formats.length ?? 0}',
          'engine_started': session.engineStarted ? '1' : '0',
          'total': '${DateTime.now().difference(probeStarted).inMilliseconds}',
        },
      );
      if (probed == null) return null;
      discovery.log(
        'quality',
        'QUALITY_FORMATS_READY',
        fields: <String, String>{
          'formats': '${probed.formats.length}',
          'limited': probed.limited ? '1' : '0',
          'source': probed.source,
        },
      );
      discovery.log(
        'subtitle',
        'SUBTITLE_ENGINE_END',
        fields: <String, String>{
          'tracks': '${probed.subtitles.length}',
          'checked': probed.captionsChecked ? '1' : '0',
        },
      );
      if (!mounted) return null;
      _hidePrepareOverlay();
      // المستخدم جرّب رابط تاني وهو مستني؟ النتيجة القديمة ماتغطيش على
      // الجديدة.
      if (url != _lastUrl.trim()) return null;
      // ترجمات وصلت قبل الفيديو؟ بقت جزء منه.
      final pending = _pendingCaptions;
      _pendingCaptions = null;
      final media = pending == null
          ? probed
          : MediaInfo(
              title: probed.title,
              uploader: probed.uploader,
              source: probed.source,
              durationSeconds: probed.durationSeconds,
              thumbnailUrl: probed.thumbnailUrl,
              formats: probed.formats,
              isDemo: probed.isDemo,
              limited: probed.limited,
              // الترجمة اللي جت من المسار السريع بتفضل لو المحرك مارجّعش
              // حاجة: الرد ده بيضيف، مايمسحش.
              // المحرك الأول، وبعده تركات InnerTube اللي المحرك مارجّعش
              // لغتها: كلها معاها رابط بنقدر ننزّله.
              // ترجمات InnerTube اتدمجت جوه الجلسة قبل كده، فـprobed.subtitles
              // فيها الاتنين. اللي وصل قبل الفيديو (pending) بيتضاف كمان.
              subtitles: mergeSubtitleSources(probed.subtitles, pending.$1),
              captionsChecked:
                  probed.captionsChecked || pending.$2 || pending.$1.isNotEmpty,
            );
      setState(() {
        _media = media;
        _searchResults = <SearchResult>[];
      });
      _mediaNotifier.value = media;
      discovery.log(
        'subtitle',
        'SUBTITLE_OPTIONS_READY',
        fields: <String, String>{
          'tracks': '${media.subtitles.length}',
          'languages': '${media.subtitles.map((t) => t.code).toSet().length}',
          'engine': '${probed.subtitles.length}',
        },
      );
      discovery.log(
        'quality',
        'QUALITY_REQUEST_END',
        fields: <String, String>{'formats': '${media.formats.length}'},
      );
      discovery.log(
        'subtitle',
        'SUBTITLE_REQUEST_END',
        fields: <String, String>{'tracks': '${media.subtitles.length}'},
      );
      // الرسم: بعد ما الشيت يبني الإطار اللي فيه السطور.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        DiscoveryTrace.instance.log(
          'quality',
          'QUALITY_UI_RENDERED',
          fields: <String, String>{
            'formats': '${media.formats.length}',
            'method': 'post_frame_after_notifier',
          },
        );
        DiscoveryTrace.instance.log(
          'subtitle',
          'SUBTITLE_UI_RENDERED',
          fields: <String, String>{
            'tracks': '${media.subtitles.length}',
            'method': 'post_frame_after_notifier',
          },
        );
      });
      if (openSheet && !_sheetOpened) {
        _sheetOpened = true;
        await _openQualitySheet();
      }
      return media;
    } on YtdlpUnavailable catch (error) {
      discovery.log(
        'quality',
        'QUALITY_REQUEST_ERROR',
        fields: <String, String>{
          'error': 'engine_unavailable',
          'stage': 'probe',
          'kind': error.kind ?? '-',
          // كلام yt-dlp نفسه: هو اللي بيقول السبب (حجب/تسجيل دخول/بلد).
          'engine': (error.engineLine ?? '-').replaceAll(RegExp(r'\s+'), ' '),
        },
      );
      // الترجمات مسار مستقل: فشل المحرك مايفشّلش الترجمات. اللي وصل من
      // InnerTube بيفضل، وبنقول في الأثر إن المحرك هو اللي وقع مش الترجمات.
      final captionsArrived =
          (_pendingCaptions?.$1.isNotEmpty ?? false) ||
          usableSubtitleTracks(
            _media?.subtitles ?? const <SubtitleTrack>[],
          ).isNotEmpty;
      discovery.log(
        'subtitle',
        captionsArrived
            ? 'SUBTITLE_ENGINE_UNAVAILABLE_KEPT_TRACKS'
            : 'SUBTITLE_ENGINE_UNAVAILABLE',
        fields: <String, String>{
          'stage': 'probe',
          'tracks':
              '${usableSubtitleTracks(_media?.subtitles ?? const <SubtitleTrack>[]).length}',
        },
      );
      if (!mounted) return null;
      _hidePrepareOverlay();
      // عندنا صفوف من InnerTube؟ الشيت بيفضل مفتوح بالقايمة دي بدل ما يتقفل
      // ويقول للمستخدم «مفيش حاجة»: الصفوف دي بتتشاهد، والتنزيل عليها مقفول.
      final fastRows = _media?.formats.isNotEmpty ?? false;
      if (fastRows) {
        discovery.log(
          'quality',
          'QUALITY_FAST_ROWS_KEPT',
          fields: <String, String>{
            'formats': '${_media?.formats.length ?? 0}',
            'kind': error.kind ?? '-',
          },
        );
        return _media;
      }
      if (_sheetOpened) {
        // الشيت اتفتح على الهوية والفحص فشل: بنقفله ونقول السبب بدل ما
        // يفضل بهيكل متحرك للأبد.
        _sheetOpened = false;
        Navigator.of(context).pop();
      }
      // فحص قديم فشل بعد ما المستخدم جرّب رابط تاني: ماينفعش يحطّ خطأ على
      // الرابط الجديد.
      if (url == _lastUrl.trim()) {
        setState(
          () => _error = humanEngineError(error.message, kind: error.kind),
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  /// «جودات أخرى»: فحص المحرك بالطلب، ونتيجته بتوصل للشيت عن طريق نفس
  /// النوتيفاير اللي الترجمة المتأخرة بتوصل بيه.
  Future<void> _requestEngineQualities() async {
    final url = _lastUrl.trim();
    if (url.isEmpty) return;
    PlayTrace.instance.log(
      'PROBE_TIMING',
      fields: <String, String>{'trigger': 'more_qualities'},
    );
    try {
      final media = await _service.probe(url);
      if (!mounted) return;
      setState(() => _media = media);
      _mediaNotifier.value = media;
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      _snack(humanEngineError(error.message, kind: error.kind));
    } catch (_) {
      if (mounted) _snack('تعذّر جلب جودات تانية دلوقتي.');
    }
  }

  Future<void> _startDownload(
    FormatOption option,
    List<DownloadOption> extras,
    SubtitleTrack? subtitle, {
    bool embedSubtitle = false,
    bool hardSubtitle = false,
    bool transcript = true,
  }) async {
    // الجودات اللي الشيت بيعرضها فعلًا بتيجي من `_mediaNotifier`: الشيت
    // بيفتح الأول على هوية من غير جودات، والصفوف بتوصل بعده. اللقطة اللي
    // اتاخدت وقت الفتح بتكون فاضية، فصف الصوت كان بيتقرا من قايمة فاضية
    // والدمج بيترفض (audio_row_missing، rows=0).
    final media = _mediaNotifier.value ?? _sheetMedia ?? _media;
    if (media == null) return;
    if (_shieldVerdict('${media.title} $_lastUrl').blocked) {
      _snack('مش هيتنزّل.');
      return;
    }

    // الترجمة بقت إعداد محفوظ، فمفيش أي فحص قبل التنزيل: الطلب بيتبني من
    // الإعدادات في شيت الجودة، والتنزيل بيبدأ على طول.
    final effectiveExtras = extras;
    // نفس الرابط بنفس الجودة وفاشل؟ بنعيد المحاولة على نفس السطر بدل ما
    // نضيف سطر تاني، عشان القائمة ماتمتليش بنسخ متكررة.
    for (final existing in _downloads) {
      if (existing.phase == DownloadPhase.failed &&
          existing.url == _lastUrl &&
          existing.formatId == option.formatId) {
        await _retry(existing);
        return;
      }
    }

    // تحذير مساحة قبل البدء: الرسالة القديمة كانت بتظهر بعد الفشل بس.
    // تحذير مش منع: لو المستخدم عايز يكمّل، بيكمّل.
    final expected = option.sizeBytes ?? 0;
    if (expected > 0) {
      final free = await _service.freeSpaceBytes();
      final warning = storageWarning(freeBytes: free, expectedBytes: expected);
      if (warning != null && mounted) _snack(warning);
    }

    // صف دمج بلا مسار صوت: المحرك بيرفضه فورًا (BAD_ARGS) قبل ما يبدأ،
    // والعنصر كان بيقف ساكت. بنقوله هنا بدل ما نضيف صف ميت.
    final wantsMerge =
        (option.formatId == null || option.formatId!.isEmpty) &&
        (option.playUrl?.isNotEmpty == true) &&
        option.kind != FormatKind.audio;
    final audioUrl = audioUrlForDownload(
      row: option,
      sheetFormats: media.formats,
    );
    if (wantsMerge && audioUrl == null) {
      PlayTrace.instance.log(
        'DOWNLOAD_BLOCKED',
        fields: <String, String>{
          'stage': 'audio_row_missing',
          'rows': '${media.formats.length}',
          'quality': option.label,
        },
      );
      _snack('الجودة دي مش جاهزة دلوقتي. جرّب جودة تانية.');
      return;
    }

    // نفس الفيديو بنفس الجودة ولسه في الطابور؟ مفيش صف تاني.
    final duplicate = _liveDuplicate(_lastUrl, bulkQualityKey(option));
    if (duplicate != null) {
      PlayTrace.instance.log(
        'DOWNLOAD_DUPLICATE',
        fields: <String, String>{
          'quality': option.label,
          'phase': duplicate.phase.name,
        },
      );
      _snack('التنزيل ده موجود في الطابور خلاص.');
      _tab.value = 1;
      return;
    }

    // حدود المقطع: بتتقرا من الفلاجز نفسها اللي الشيت بعتها، فبتعيش مع
    // العنصر في الطابور وبعد إعادة التشغيل، وبتتطبق على أي مسار تنزيل.
    final trim = parseTrimSection(effectiveExtras);
    final item = DownloadItem(
      id: 'pending-${DateTime.now().microsecondsSinceEpoch}',
      tappedAt: DateTime.now(),
      trimStart: trim?.start,
      trimEnd: trim?.end,
      trimByEngine: false,
      durationSeconds: media.durationSeconds,
      title: displayTitle(media.title),
      label: option.kind == FormatKind.audio
          ? '${option.label} · صوت'
          : '${option.label} · MP4',
      phase: DownloadPhase.queued,
      isDemo: media.isDemo,
      formatId: option.formatId,
      height: option.height,
      kind: option.kind,
      audioFormat: option.audioFormat,
      audioQuality: option.audioQuality,
      isAudio: option.kind == FormatKind.audio,
      expectedBytes: option.sizeBytes,
      extras: effectiveExtras,
      subtitle: subtitle,
      subtitleTracks: media.subtitles,
      thumbnailUrl: media.thumbnailUrl,
      // الترجمة جوّه الفيديو محتاجة معرّف الفيديو لو حصلت إعادة محاولة.
      videoId: youtubeVideoId(_lastUrl),
      clientSet: media.clientSet,
      embedSubtitle: embedSubtitle && subtitle != null,
      hardSubtitle: hardSubtitle && subtitle != null,
      saveTranscript: transcript && subtitle != null,
      // صف من رد InnerTube: رابط الفيديو ورابط الصوت بيتحفظوا مع العنصر،
      // فالتنزيل بيمشي على مسار الدمج حتى بعد إعادة تشغيل التطبيق.
      playUrl: option.playUrl,
      audioUrl: audioUrl,
      // الرابط الأصلي بيتحفظ مع العنصر: زرار «إعادة المحاولة» بيحتاجه،
      // ومن غيره كان بيقول «الرابط مش محفوظ» ويبقى زرار ميت.
      url: _lastUrl,
    );
    // العنصر بيتضاف في آخر القائمة، فترتيب القائمة هو ترتيب الطابور.
    setState(() => _downloads.add(item));
    _persistHistory();
    // التنزيل اتحط في الطابور: البلوك المموّه مابقاش له لازمة، بيتقفل
    // فورًا. قبل كده كان بيفضل على الشاشة بعد ما المستخدم يختار جودة.
    _hidePrepareOverlay();
    // مصدر سريع (فيسبوك/تيك توك): بننزّل الرابط المباشر بنفسنا وننشره،
    // ومابنلمسش المحرك خالص. أي فشل بيرجّع العنصر للطابور العادي.
    final fast = _lastFastSource;
    if (fast != null && (item.url ?? '').trim() == _lastUrl.trim()) {
      unawaited(_runFastDownload(item, fast));
      return;
    }
    // الطابور بيقرر: لو فيه مكان بيبدأ فورًا، وإلا بيفضل «في الانتظار».
    _pumpQueue();
  }

  /// تنزيل صف من رد InnerTube: فيديو + صوت + دمج + نشر في المكتبة.
  ///
  /// التقدّم بيوصل على نفس قناة المحرك بنفس رقم العملية، فالصف في شاشة
  /// التنزيلات بيتحرّك زي أي تنزيل تاني من غير أي كود إضافي في الواجهة.
  Future<void> _runMerged(
    DownloadItem item,
    FormatOption option,
    String playUrl,
    String stagingKey,
  ) async {
    // يوتيوب progressive: الفيديو والصوت في ملف واحد جاهز، فمفيش دمج ولا
    // محرك. بننزّله على طول بنفس هيدرات العميل اللي جاب الرابط، والتقدّم
    // بيتحرك من أول بايت. لو أي شرط مش مظبوط أو النقل فشل، المسار بيرجع
    // للمحرك زي ما كان.
    final directUrl = (option.playUrl ?? playUrl);
    // الترجمة بتتدمج جوّه الملف في المحرك، فلو فيه ترجمة مطلوبة بنسيب
    // المسار للمحرك بدل ما ننزّل ملف من غيرها.
    var useDirect = item.subtitle == null &&
        !item.isAudio &&
        (item.audioUrl == null || item.audioUrl!.isEmpty) &&
        option.hasAudio &&
        directUrl.isNotEmpty &&
        (option.mimeType.isEmpty || option.mimeType.startsWith('video/mp4'));
    if (useDirect && _wifiOnly) {
      // قاعدة «Wi-Fi فقط» بتتحقق هنا كمان، مش في المحرك بس.
      await _refreshNetworkType();
      useDirect = _networkType == 'wifi';
    }
    if (useDirect) {
      DiscoveryTrace.instance.log('quality', 'YOUTUBE_FAST', fields: <String, String>{
        'path': 'direct_prog',
        'itag': option.itag.isEmpty ? '-' : option.itag,
        'h': '${option.height ?? 0}',
        'mime': option.mimeType.isEmpty ? '-' : option.mimeType,
      });
      await _runFastDownload(
        item,
        FastSource(
          kind: 'youtube_direct',
          title: item.title,
          url: directUrl,
          expectedBytes: option.sizeBytes,
          headers: option.userAgent.isEmpty
              ? const <String, String>{}
              : <String, String>{'User-Agent': option.userAgent},
        ),
      );
      return;
    }
    final jobId = 'merged-$stagingKey';
    setState(() {
      item.id = jobId;
      item.phase = DownloadPhase.running;
      item.percent = 0;
      item.message = null;
    });
    _persistHistory();
    try {
      final path = await _service.downloadMerged(
        videoUrl: playUrl,
        audioUrl: item.audioUrl,
        title: item.title,
        quality: option.label,
        jobId: jobId,
        audio: item.isAudio,
        height: option.height,
        // لغة المصدر بس: المترجمة آليًا بترد 429، والملف بيتحط جوّه الفيديو.
        subtitleLang: item.subtitle?.code,
        pageUrl: item.url ??
            (item.videoId == null
                ? null
                : 'https://www.youtube.com/watch?v=${item.videoId}'),
        // المسار السريع محتاج الـUA اللي الرابط اتصدر عشانه، وأصل
        // الاستخراج للتقرير، وقاعدة «Wi-Fi فقط» قبل ما يفتح اتصال.
        userAgent: option.userAgent,
        clientSet: item.clientSet,
        thumbUrl: item.thumbnailUrl ?? '',
        wifiOnly: _wifiOnly,
        // حد السرعة من إعدادات التنزيل، على نفس القناة اللي المسار السريع
        // بيمشي عليها (throttle واحد مش اتنين).
        speedLimitKbps: _downloadSettings.speedLimitKbps,
      );
      if (!mounted) return;
      setState(() {
        item.phase = DownloadPhase.done;
        item.percent = 100;
        item.savedPath = path;
        item.speedBytesPerSecond = null;
        item.etaSeconds = null;
      });
      _persistHistory();
      _pumpQueue();
      // الترجمة على مسار الدمج: المحرك مابيشتغلش هنا خالص، فمفيش
      // --write-subs. بنجيب ملف الترجمة من رابط التركة اللي المستخدم
      // اختارها ونحطه جنب الفيديو بنفس اسمه — نفس دالة مسار المحرك.
      if (item.subtitle != null) {
        unawaited(_finishSubtitle(item, const <String, dynamic>{}));
      }
    } on PlatformException catch (error) {
      if (!mounted) return;
      // كود المنصة (BAD_ARGS وغيره) هو اللي بيقول ليه الدمج مات من أول خطوة.
      PlayTrace.instance.log(
        'MERGED_FAIL',
        fields: <String, String>{
          'code': error.code,
          'has_audio': (item.audioUrl?.isNotEmpty == true) ? '1' : '0',
          'quality': option.label,
        },
      );
      setState(() {
        item.phase = DownloadPhase.failed;
        item.message = error.code == 'BAD_ARGS'
            ? 'الجودة دي مش جاهزة دلوقتي. جرّب جودة تانية.'
            : ErrorMapper.genericFailure;
        item.friendlyMessage = true;
        item.percent = 0;
      });
      _persistHistory();
      _pumpQueue();
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() {
        item.phase = DownloadPhase.failed;
        item.message = error.message;
        // جملة جاهزة للمستخدم: الكارت بيعرضها زي ما هي.
        item.friendlyMessage = true;
        item.percent = 0;
      });
      _persistHistory();
      _pumpQueue();
    } catch (_) {
      if (!mounted) return;
      PlayTrace.instance.log(
        'MERGED_FAIL',
        fields: <String, String>{
          'code': 'DART',
          'has_audio': (item.audioUrl?.isNotEmpty == true) ? '1' : '0',
          'quality': option.label,
        },
      );
      setState(() {
        item.phase = DownloadPhase.failed;
        item.message = ErrorMapper.genericFailure;
        item.friendlyMessage = true;
      });
      _persistHistory();
      _pumpQueue();
    }
  }

  /// الحجم المتوقع للطلب: فيديو + صوت، لأن الدمج بيكتب الاتنين الأول.
  int? _expectedBytesFor(FormatOption option) {
    final video = option.sizeBytes;
    if (option.kind == FormatKind.audio) return video;
    final media = _media;
    int? audio;
    if (media != null) {
      for (final format in media.formats) {
        if (format.kind != FormatKind.audio) continue;
        final size = format.sizeBytes;
        if (size == null || size <= 0) continue;
        if (audio == null || size > audio) audio = size;
      }
    }
    if (video == null) return audio;
    return video + (audio ?? 0);
  }

  /// بينفّذ التنزيل لعنصر موجود بالفعل، سواء جديد أو بعد إعادة محاولة.
  Future<void> _run(
    DownloadItem item,
    FormatOption option, {
    bool resume = false,
  }) async {
    if (item.isDemo) {
      _simulateProgress(item);
      return;
    }
    // مفتاح مجلد التنزيل المؤقت: بيتولد مرة واحدة ويفضل مع العنصر، عشان
    // التكميل يستخدم نفس المجلد.
    final stagingKey =
        item.stagingKey ?? DateTime.now().millisecondsSinceEpoch.toString();
    item.stagingKey = stagingKey;
    // الترجمة شغل المحرك: الفلاجز بتتبني من العنصر نفسه وقت الطلب، فالتكميل
    // وإعادة المحاولة بعد إعادة تشغيل التطبيق بيطلبوا الترجمة كمان.
    final extras = <DownloadOption>[
      ...item.extras,
      if (item.subtitle != null &&
          !item.extras.any((option) => option.key == '--write-subs'))
        ...subtitleOptions(item.subtitle!),
    ];
    // صف جاي من رد InnerTube (مفيش formatId): مسار مختلف تمامًا — تنزيل
    // الفيديو والصوت ودمجهم بـffmpeg، بدل ما المحرك يستخرج كل حاجة من جديد.
    final playUrl = item.playUrl;
    if ((item.formatId == null || item.formatId!.isEmpty) &&
        playUrl != null &&
        playUrl.isNotEmpty &&
        !item.isDemo) {
      await _runMerged(item, option, playUrl, stagingKey);
      return;
    }
    try {
      final jobId = await _service.startDownload(
        url: item.url ?? _lastUrl,
        option: option,
        folder: _folder,
        wifiOnly: _wifiOnly,
        expectedBytes: _expectedBytesFor(option),
        stagingKey: stagingKey,
        resume: resume || (item.stagingKey != null && item.percent > 0),
        extras: extras,
        embedSubtitle: item.embedSubtitle,
      );
      if (!mounted) return;
      // المحرك رد برقم العملية: من هنا لحد أول حدث تقدّم هو وقت التهيئة
      // الفعلي (python + yt-dlp). بنقيسه عشان يبقى في التقرير.
      final tapped = item.tappedAt;
      final ackMs = tapped == null ? null : DateTime.now().difference(tapped).inMilliseconds;
      setState(() {
        item.id = jobId;
        item.ackMs = ackMs;
      });
      PlayTrace.instance.log(
        'DOWNLOAD_ACK',
        fields: <String, String>{
          'ms': ackMs?.toString() ?? '-',
          'warm': _engineWarm ? '1' : '0',
        },
      );
      _persistHistory();
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() {
        item.phase = DownloadPhase.failed;
        item.starting = false;
        item.message = humanEngineError(error.message, kind: error.kind);
      });
      _persistHistory();
      // العنصر اتعلّم «فشل»، فمكانه في الطابور لازم يتفتح للي بعده.
      _pumpQueue();
    } catch (_) {
      // أي خطأ تاني (قناة مش موجودة، قيمة مش متوقعة) ممنوع يسيب العنصر
      // «شغّال» للأبد ويقفل الطابور.
      if (!mounted) return;
      setState(() {
        item.phase = DownloadPhase.failed;
        item.starting = false;
        item.message = 'تعذّر بدء التنزيل.';
      });
      _persistHistory();
      _pumpQueue();
    }
  }

  /// إيقاف مؤقت: العملية بتتقفل، والمجلد المؤقت بيفضل، والعنصر بيتعلّم
  /// «متوقف». المكان اللي فضل فاضي في الطابور بيدخل فيه اللي بعده.
  Future<void> _pauseDownload(DownloadItem item) async {
    if (!item.isActive) return;
    setState(() {
      item.phase = DownloadPhase.paused;
      item.speedBytesPerSecond = null;
      item.etaSeconds = null;
    });
    try {
      await _service.pause(item.id);
    } catch (_) {
      // العملية خلصت قبل الضغط، مش مشكلة.
    }
    _persistHistory();
    _pumpQueue();
    _snack('اتوقف مؤقتًا. تقدر تكمّل من نفس المكان.');
  }

  /// تكميل تنزيل متوقف: بيرجع الطابور، وبيبدأ بـ`--continue` على نفس
  /// المجلد المؤقت.
  void _resumeDownload(DownloadItem item) {
    if (!item.isPaused) return;
    setState(() {
      item.id = 'pending-${DateTime.now().microsecondsSinceEpoch}';
      item.phase = DownloadPhase.queued;
      item.message = null;
    });
    _persistHistory();
    _pumpQueue();
  }

  /// إعادة محاولة تنزيل فاشل بنفس الرابط ونفس الجودة.
  Future<void> _retry(DownloadItem item) async {
    final url = item.url;
    if (url == null || url.isEmpty) {
      _snack('الرابط مش محفوظ، الصقه من جديد.');
      return;
    }
    setState(() {
      // المعرّف بيفضل زي ما هو: مجلد المحاولة اسمه نفس المعرّف
      // (cacheDir/merged/<id>)، والمحرك بيستكمل بـ--continue من نفس
      // الملف. تغيير المعرّف هنا كان معناه مجلد جديد و«من الأول» —
      // وده اللي حصل لما النت فصل عند ٥٠٪.
      item.phase = DownloadPhase.queued;
      item.message = null;
      item.savedPath = null;
      item.speedBytesPerSecond = null;
      item.etaSeconds = null;
      // بنحافظ على مجلد المحاولة: «--continue» بيكمّل من آخر بايت نزل بدل
      // ما ينزّل الفيديو كله تاني. لو الملف المؤقت تالف، المحرك بيبدأ من
      // الأول لوحده.
      item.merging = false;
    });
    _persistHistory();
    _pumpQueue();
  }

  /// فتح الملف اللي خلص.
  /// فتح الملف اللي خلص: المشغّل بتاع التطبيق نفسه، مش تطبيق بره.
  ///
  /// لو الملف مش موجود على الجهاز (اتمسح من بره) بنقولها بصراحة بدل ما
  /// نفتح مشغّل خارجي على حاجة مش موجودة.
  Future<void> _openItem(DownloadItem item, {bool fromVault = false}) async {
    final path = item.savedPath;
    if (path == null || path.isEmpty) {
      _snack('مسار الملف مش معروف.');
      return;
    }
    // content:// (ملف رجع من الخزنة عن طريق مجلد اختاره المستخدم) أو مسار
    // نسبي من نسخة قديمة: بنجرّب نحوّله لمسار حقيقي الأول عشان المشغّل
    // يفتحه جوه التطبيق. لو العمود _data مش متاح (SAF) بنفتح المرجع في
    // تطبيق تاني بدل ما الدوسة تفشل.
    var resolved = path;
    if (!resolved.startsWith('/')) {
      final local = await _service.resolvePath(resolved);
      if (local == null || !local.startsWith('/')) {
        final opened = await _service.openFile(resolved, isAudio: item.isAudio);
        if (!opened.ok) _snack(openFailureMessage(opened));
        return;
      }
      resolved = local;
    }
    final file = File(resolved);
    if (!await file.exists()) {
      _snack('الملف مش موجود على الجهاز، يمكن اتمسح.');
      return;
    }
    // ترجمة جنب الملف: اللي اتحفظ مع التنزيل، وإلا ملف .vtt/.srt جنبه.
    // مهلة قصيرة: الترجمة إضافة، ومش لازم تأخّر دوسة «فتح» ولا لحظة. لو
    // الملفات بطيئة بنفتح الفيديو من غير ترجمة بدل ما نحس إن الزرار ميت.
    String? sidecar;
    try {
      sidecar = await sidecarFileFor(
        videoPath: path,
        savedPath: item.subtitlePath,
      ).timeout(const Duration(seconds: 2));
    } catch (_) {
      sidecar = null;
    }
    if (!mounted) return;
    if (fromVault) {
      // فيلم جوّه الخزنة: منع لقط الشاشة بيفضل شغال لحد ما الخزنة تتقفل.
      await _vaultLock.setSecure(true);
      if (!mounted) return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          title: item.title,
          url: path,
          quality: item.label,
          isLocal: true,
          // فيديو من الخزنة: إشعار التشغيل مايكشفش عنوانه على شاشة القفل.
          vaulted: fromVault || item.inVault,
          // الملف المحلي لو فشل يفتح جوه التطبيق: زرار يفتحه بمشغّل تاني،
          // بدوسة من المستخدم. مفيش فتح تلقائي لتطبيق برّه.
          onOpenExternal: () async {
            final opened = await _service.openFile(path, isAudio: item.isAudio);
            if (!opened.ok && mounted) _snack(openFailureMessage(opened));
          },
          visitorData: _innerTube.visitorData,
          subtitles: sidecar == null
              ? const <SubtitleTrack>[]
              : <SubtitleTrack>[
                  SubtitleTrack(code: 'ar', name: 'ترجمة', filePath: sidecar),
                ],
        ),
      ),
    );
  }

  /// فتح مجلد الملف في تطبيق الملفات: فيديو في Movies/Safi أو صوت في
  /// Music/Safi، حسب نوع العنصر.
  Future<void> _openFolder(DownloadItem item) async {
    // ملف عليه ترجمة أو نص: المجلد اللي المستخدم بيدوّر عليه هو مجلد
    // الترجمات، مش مجلد الفيديو. وباقي الملفات: مجلد الوسائط بتاعها.
    final hasText =
        (item.subtitlePath ?? '').isNotEmpty ||
        (item.transcriptPath ?? '').isNotEmpty;
    final opened = await _service.openFolder(
      isAudio: item.isAudio,
      target: hasText ? 'transcripts' : '',
    );
    if (!opened.ok) {
      _snack(openFailureMessage(opened, folder: true));
      return;
    }
    // السلسلة ممكن تنزل لمجلد أعلى: بنقول للمستخدم هو فتح فين.
    if (opened.where.isNotEmpty && opened.where != 'transcripts' &&
        opened.where != (item.isAudio ? 'Music/Safi' : 'Movies/Safi') &&
        opened.where != 'media_collection') {
      _snack('فتحت ${opened.where}');
    }
  }

  /// «مجلد صافي»: بيفتح مجلد التطبيق في تطبيق الملفات.
  ///
  /// مش مجلد واحد لكل حاجة: أندرويد بيرفض كتابة الفيديو والصوت في مجلد
  /// واحد في أول التخزين (كل مجموعة ليها مجلدات مسموحة)، فالباب بيفتح
  /// المكان اللي فيه الأغلبية — Movies/Safi — ولو مش موجود بينزل لمكان
  /// تاني فيه ملفات التطبيق.
  Future<void> _openSafiFolder() async {
    final opened = await _service.openFolder(isAudio: false, target: 'safi');
    if (!opened.ok) {
      _snack(openFailureMessage(opened, folder: true));
      return;
    }
    if (opened.where.isNotEmpty &&
        opened.where != 'Safi' &&
        opened.where != 'media_collection') {
      _snack('مجلد صافي لسه فاضي، فتحت ${opened.where}');
    }
  }

  /// «فتح مجلد الترجمات» من شاشة التنزيلات أو شاشة النص.
  Future<void> _openTranscriptsFolder() async {
    final opened = await _service.openFolder(
      isAudio: false,
      target: 'transcripts',
    );
    if (!opened.ok) {
      _snack(openFailureMessage(opened, folder: true));
      return;
    }
    if (opened.where.isNotEmpty && opened.where != 'transcripts') {
      _snack('مجلد صافي لسه فاضي، فتحت ${opened.where}');
    }
  }

  /// مشاركة الملف اللي خلص مع تطبيق تاني.
  Future<void> _shareItem(DownloadItem item) async {
    final path = item.savedPath;
    if (path == null || path.isEmpty) {
      _snack('مسار الملف مش معروف.');
      return;
    }
    final shared = await _service.shareFile(path, isAudio: item.isAudio);
    if (!shared.ok) {
      // الجملة من الكود اللي رجع: «مفيش تطبيق» مش زي «الملف اتمسح».
      PlayTrace.instance.log(
        'SHARE_FAIL',
        fields: <String, String>{
          'err': shared.err.isEmpty ? '-' : shared.err,
          'detail': _redact(shared.detail),
          'audio': item.isAudio ? '1' : '0',
        },
      );
      _snack(shareFailureMessage(shared));
    }
  }

  /// تقدّم تجريبي، بيشتغل بس في وضع العرض لما المحرك مش موصول.
  void _simulateProgress(DownloadItem item) {
    _demoTimer?.cancel();
    var tick = 0;
    _demoTimer = Timer.periodic(const Duration(milliseconds: 350), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (item.phase != DownloadPhase.running) {
        timer.cancel();
        return;
      }
      tick++;
      setState(() {
        item.percent = (item.percent + 3.4).clamp(0, 100);
        item.speedBytesPerSecond = 3200000 + (tick % 5) * 120000;
        item.etaSeconds = ((100 - item.percent) * 0.28).round();
        if (item.percent >= 100) {
          item.phase = DownloadPhase.done;
          timer.cancel();
        }
      });
      if (item.phase == DownloadPhase.done) {
        _persistHistory();
        _pumpQueue();
      }
    });
  }

  String _lastUrl = '';

  /// لقطة الفحص اللي شيت الجودات مفتوح عليها. بتتفضّل على `_media` وقت
  /// الضغط، عشان الصف اللي المستخدم شايفه ومسار الصوت بتاعه من نفس اللقطة.
  MediaInfo? _sheetMedia;

  /// نص شريط البحث لما الرابط جاي من برّه (مشاركة أو حافظة).
  final ValueNotifier<String> _searchText = ValueNotifier<String>('');

  void _showInBox(String url) {
    if (_searchText.value != url) _searchText.value = url;
  }

  void _setUrl(String url) {
    _lastUrl = url;
    _schedulePrefetch(url);
  }

  List<SubtitleTrack>? _tracksFromEvent(Object? raw) =>
      subtitleTracksFromPayload(raw);

  /// فحص مبكر للرابط بعد ما المستخدم يخلص كتابته: الاستخراج بيبدأ قبل ما
  /// يدوس تنزيل، فشيت الجودة بيفتح على طول بدل ما يستنى دقيقة.
  void _schedulePrefetch(String url) {
    _prefetchTimer?.cancel();
    final text = url.trim();
    if (text.isEmpty || !UrlValidator.isAllowed(text)) return;
    _prefetchTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted || _probing) return;
      // نفس الرابط اللي اتعرض قبل كده: مفيش حاجة نعملها.
      if (_media != null && _lastPrefetched == text) return;
      _lastPrefetched = text;
      _service
          .probe(text)
          .then((media) {
            if (!mounted || _lastUrl.trim() != text) return;
            if (_media != null) return;
            setState(() => _media = media);
            _mediaNotifier.value = media;
          })
          .catchError((Object _) {
            // الفحص المبكر مش وعد: لو فشل، الفحص العادي وقت الضغط بيقول السبب.
          });
    });
  }

  /// نفس السناك بار، بس معاه زرار «إعادة المحاولة» بيكمّل تثبيت النسخة
  /// اللي نزلت خلاص، مش بينزّلها تاني.
  void _snackRetry(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        safiSnackBar(
          message,
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'إعادة المحاولة',
            textColor: SafiColors.gold,
            onPressed: _resumeInstall,
          ),
        ),
      );
  }

  void _snack(String message) {
    if (!mounted) return;
    // قصير وسريع: الرسالة بتظهر على طول، وبتقعد ١.٨ ثانية، وبتشيل اللي
    // قبلها بدل ما يستنى دوره.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(safiSnackBar(message));
  }

  /// صف المواقع: كل شريحة بتفتح موقعها في المتصفح الداخلي، بنفس الشريط
  /// السفلي. المسار ده مابيلمسش المحرك خالص.
  /// شرائح المواقع: كلها بتفتح جوّه التطبيق. يوتيوب بيفتح صفحة بحث بس -
  /// صفحته الرئيسية فيها فيديوهات جاهزة، ومفيش حاجة بتظهر قبل البحث.
  void _openSite(String url) {
    // يوتيوب مالوش صفحة جوّه صافي: أي رابط بتاعه بيودّي على بحثنا.
    if (siteRouteFor(url) == SiteRoute.safiSearch) {
      _focusSearch();
      return;
    }
    _openBrowser(url: url);
  }

  /// البحث هو سطح يوتيوب في صافي: بنفضّي نتايج قديمة وبنحط المؤشر في الخانة،
  /// فمفيش صفحة يوتيوب تتحمّل ولا حد يعلق جوّاها.
  void _focusSearch() {
    setState(() {
      _searchResults = <SearchResult>[];
      _searchQuery = '';
      _searchDone = false;
      _media = null;
      _mediaNotifier.value = null;
      _error = null;
    });
    _searchFocus.requestFocus();
  }

  /// فتح نفس الرابط في متصفح الجهاز: المسار البديل الوحيد من جوّه المتصفح.
  Future<void> _openExternal(String url) async {
    final opened = await AppLauncher.open(url);
    if (!opened) _snack('مش قادر أفتح الرابط ده على الجهاز.');
  }

  /// تبويب «الموسيقى» بيفتح شيت الجودة على الصوت جاهز.
  /// «اختر الجودة» من كارت الفيديو: نفس مسار الفحص اللي البحث واللصق
  /// بيستخدموه، فالشيت مايتفتحش قبل ما الفحص يبدأ.
  Future<void> _chooseQualityFromCard() async {
    final media = _media;
    if (media == null) {
      _snack('الصق رابط الأول، وبعدها اختار الجودة.');
      return;
    }
    // الجودات موجودة أصلًا: مفيش داعي لفحص تاني، بنفتح الشيت على طول.
    if (media.formats.isNotEmpty) {
      await _openQualitySheet();
      return;
    }
    await _probe(_lastUrl, openSheet: true);
  }

  Future<void> _openQualitySheet({bool preferAudio = false}) async {
    final media = _media;
    if (media == null) {
      _snack('الصق رابط الأول، وبعدها اختار الجودة.');
      return;
    }
    // لقطة الشيت: الصفوف اللي المستخدم شايفها والصف اللي بيدوس عليه لازم
    // يتقروا من نفس اللقطة. الحالة الحيّة بتتغيّر لو المحرك بعت جودات وهو
    // فاتح الشيت، وساعتها صف الصوت بيضيع والدمج بيترفض فورًا.
    _sheetMedia = media;
    unawaited(_warmEngine());
    try {
      await showFormatSheet(
        context: context,
        media: media,
        // خدمة الترجمة بتحتاج رابط الفيديو نفسه.
        videoUrl: _lastUrl,
        // لغات الترجمة الحقيقية من يوتيوب: من غيرها الشيت كان بيعرض لغات
        // الفيديو نفسه بس.
        translationLanguages: _translationLanguages,
        transcriptApi: _transcriptApi,
        visitorData: _innerTube.visitorData,
        // لسه مفيش جودات: الشيت بيعرض هيكل متحرك بدل ما يبقى فاضي.
        loading: media.formats.isEmpty,
        folder: _folder,
        folders: _folders,
        preferAudio: preferAudio,
        mediaNotifier: _mediaNotifier,

        // الجودات الجاية من مسار سريع ناقصة بطبعها: «جودات أخرى» بيشغّل
        // فحص المحرك بالطلب، وبيختفي بعد ما يتشغّل مرة.
        onMoreQualities: _lastFastSource == null ? null : _requestEngineQualities,
        onStart: _startDownload,
        onPrepareWatch: prepareForWatch,
        // صف من InnerTube: بيتشغّل على طول من رابطه (مفيش formatId للمحرك).
        // رابط صف سريع: مانفتحوش المشغّل غير لما نتأكد إنه بيتحرك.
        provePlayable: _provePlayable,
        // التجهيز خلص: المشغّل بيتفتح على الملف اللي اتحضّر. قبل كده الشيت
        // كان بينادي onPlayPrepared وهو مش متوصّل، فالتجهيز بينجح والمشغّل
        // مابيتفتحش — الفيديو بيتحضّر ويتساب.
        onPlayPrepared: (path, label) async {
          if (!mounted) return;
          PlayTrace.instance.log(
            'PLAYER_PUSH_BEGIN',
            fields: <String, String>{'from': 'sheet'},
          );
          _playerOpenCount += 1;
          try {
            await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PlayerScreen(
                title: _media?.title ?? '',
                url: path,
                quality: label,
                subtitles: _media?.subtitles ?? const <SubtitleTrack>[],
                visitorData: _innerTube.visitorData,
                isLocal: true,
                isYouTube: _media != null && _isYouTubeSource(_media!),
              ),
            ),
            );
          } finally {
            if (_playerOpenCount > 0) _playerOpenCount -= 1;
            // المشغّل اتقفل: سيرفر المانيفست بيتقفل معاه (مفيش سوكيت سايب).
            unawaited(_dashHost.close());
          }
        },
        onPlayDirect: (url, label) async {
          if (!mounted) return;
          PlayTrace.instance.begin(
            videoHash: PlayTrace.hashVideo(_lastUrl),
            source: 'fast_row',
          );
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PlayerScreen(
                title: _media?.title ?? '',
                url: url,
                quality: label,
                subtitles: _media?.subtitles ?? const <SubtitleTrack>[],
                visitorData: _innerTube.visitorData,
                isYouTube: true,
              ),
            ),
          );
        },
      );
    } finally {
      _sheetMedia = null;
    }
    // الشيت اتقفل: المرة الجاية تفتح تاني (من غير العلم ده كانت بتفتح مرة واحدة).
    _sheetOpened = false;
  }

  /// إلغاء تنزيل شغّال: الحالة بتتغيّر في الواجهة فورًا، وبعدها بنبلغ المحرك.
  /// لو المحرك رفض (العملية خلصت قبل الضغط) الحالة بتفضل «ملغي» ومفيش كراش.
  Future<void> _cancelDownload(DownloadItem item) async {
    // الإظهار شغل المحرك بعد ما التنزيل خلص: الصف مش «شغّال» بس الشغل
    // مستمر، فالإلغاء لازم يوصل للمحرك مش للطابور.
    if (item.postStage == PostStage.burn.name) {
      try {
        await _service.cancelBurn();
      } catch (_) {
        // المحرك مش شغّال أصلًا: مفيش حاجة تتلغي.
      }
      if (!mounted) return;
      setState(() {
        item.postStage = '';
        item.postPercent = 0;
      });
      _persistHistory();
      _snack('اتلغى إظهار الترجمة، والفيديو نزل بملف ترجمة جنبه.');
      return;
    }
    if (!item.isActive) return;
    _fastCancelled.add(item.id);
    _tokenFor(item.id).cancel();
    setState(() {
      item.phase = DownloadPhase.cancelled;
      item.speedBytesPerSecond = null;
      item.etaSeconds = null;
    });
    try {
      await _service.cancel(item.id);
    } catch (_) {
      // العملية مش موجودة في المحرك أصلًا.
    }
    _persistHistory();
    _snack('اتلغى التنزيل.');
    // مش بنحرّك الطابور هنا: رجوع النداء معناه إن الطلب اتقبل، مش إن
    // العامل خلص. الطابور بيتحرك من حدث «cancelled» النهائي.
  }

  /// حذف العنصر من القائمة بس. الملف اللي خلص بيفضل على الجهاز.
  void _removeDownload(DownloadItem item) {
    final wasActive = item.isActive;
    setState(() => _downloads.removeWhere((entry) => entry.id == item.id));
    if (wasActive) {
      _service.cancel(item.id).catchError((Object _) {});
    }
    // الحذف بيشيل الصف من السجل بس. الملف اللي على الجهاز مش بيتلمس.
    _persistHistory();
    _pumpQueue();
  }

  /// صفحة الأدمن: سبع دوسات على سطر الإصدار، وبعدها تأكيد بقفل الشاشة.
  Future<void> _openAdmin() async {
    final ok = await _service.confirmAdmin();
    if (!mounted) return;
    if (!ok) {
      _snack(
        'صفحة الأدمن بتفتح بعد تأكيد قفل الشاشة. اتأكد إن فيه قفل على الجهاز.',
      );
      return;
    }
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AdminScreen()));
  }

  /// تحديث محرك yt-dlp من داخل التطبيق.
  ///
  /// المكتبة مابتدّيش نسبة تقدّم، فبنعرض انتظار غير محدد وبعدها الإصدار
  /// وتاريخ آخر تحديث، والاتنين بيتحفظوا على الجهاز.
  Future<void> _updateEngine() async {
    if (_updatingEngine) return;
    setState(() => _updatingEngine = true);
    final result = await _service.updateEngine();
    final version = result.version ?? await _service.engineVersion();
    final now = DateTime.now();
    if (!mounted) return;
    setState(() {
      _updatingEngine = false;
      if (result.ok) {
        _engineVersion = version;
        _engineUpdatedAt = now;
      }
    });
    if (result.ok) {
      await _storage.saveEngineUpdate(at: now, version: version);
      if (!mounted) return;
      _snack(
        result.wasAlreadyCurrent
            ? 'المحرك محدّث بالفعل.'
            : 'اتحدّث المحرك${version == null ? '' : ' لـ$version'}.',
      );
    } else {
      _snack('تعذّر تحديث المحرك: ${result.error ?? 'سبب غير معروف'}');
    }
  }

  /// نهاية شاشة أول تشغيل: بنحفظ الاختيارات ونعلّم إنها اتعرضت.
  /// فحص التحديث من صفحة الإصدارات. لو الفحص فشل بنقول إنه فشل، مابنقولش
  /// إن التطبيق محدّث.
  Future<void> _checkForUpdate() async {
    setState(() {
      _updateStatus = UpdateCheckStatus.checking;
      _updateError = null;
    });
    final result = await UpdateService().check();
    _lastUpdateCheck = DateTime.now();
    if (!mounted) return;
    setState(() {
      _updateStatus = result.status;
      _updateInfo = result.info;
      _updateError = result.error;
    });
    // فيه تحديث فعلي؟ هنا بس بنطلب صلاحية الإشعارات: الطلب بقى له معنى.
    if (result.status == UpdateCheckStatus.available) _askForNotifications();
  }

  /// صلاحية الإشعارات (أندرويد ١٣+): مرة واحدة في الجلسة، وبعد ما يظهر تحديث.
  ///
  /// لو رفضها المستخدم، مفيش إشعار — والكارت الذهبي في الرئيسية بيفضل يعمل
  /// نفس الشغل.
  Future<void> _askForNotifications() async {
    if (_askedForNotifications) return;
    _askedForNotifications = true;
    if (await _updateNotifier.canNotify()) return;
    await _updateNotifier.requestPermission();
  }

  /// بيترجم مسار جاي من إشعار التحديث لتاب، وبيزوّد اللمحة على صف التحديث.
  void _handleRoute(String route) {
    final tab = UpdateRoute.tabFor(route);
    if (tab == null || !mounted) return;
    _tab.value = tab;
    if (UpdateRoute.focusesUpdate(route)) setState(() => _updateFocusToken++);
  }

  /// تنزيل نسخة التحديث وتثبيتها.
  ///
  /// التنزيل نفسه في خدمة أندرويد أمامية (عشان يكمّل لو المستخدم خرج من
  /// التطبيق، وبإشعار فيه النسبة). هنا بنسأل عن الحالة كل نص ثانية ونعرض
  /// النسبة في شاشة الإعدادات، ولما الخدمة تخلص بنكمّل بنفس رسائل زمان.
  ///
  /// قاعدة واحدة بتمنع التكرار اللي كان بيحصل: الطلب بيتجاهل لو فيه تنزيل
  /// شغّال، والخدمة نفسها بتبدأ من الملف المنزّل لو كان موجود ومطابق بدل ما
  /// تنزّله تاني.
  Future<void> _installUpdate() async {
    final info = _updateInfo;
    if (info == null || _installStage == UpdateInstallStage.downloading) return;
    setState(() {
      _installStage = UpdateInstallStage.downloading;
      _installError = null;
      _installingUpdate = true;
      _updateProgress = 0;
    });
    final started = await _updateDownloader.start(
      info.downloadUrl,
      expectedBytes: info.sizeBytes,
    );
    if (!mounted) return;
    if (!started) {
      setState(() {
        _installStage = UpdateInstallStage.failed;
        _installingUpdate = false;
        _updateProgress = null;
        _installError = 'مقدرتش أبدأ تنزيل التحديث.';
      });
      return;
    }
    _updatePoll?.cancel();
    var idlePolls = 0;
    _updatePoll = Timer.periodic(const Duration(milliseconds: 500), (
      timer,
    ) async {
      final state = await _updateDownloader.state();
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (state == null) return;
      if (state.running) {
        idlePolls = 0;
        setState(() => _updateProgress = state.fraction);
        return;
      }
      if (state.phase == 'idle') {
        // الخدمة مابدأتش: بنستنى ٣ ثواني، وبعدها بنقول إنها مبدأتش بدل ما
        // الصف يفضل بيفحص للأبد من غير أي نتيجة.
        idlePolls++;
        if (idlePolls < 6) return;
      } else if (!state.finished) {
        return;
      }
      timer.cancel();
      _updatePoll = null;
      _applyInstallState(state);
    });
  }

  /// بيحوّل حالة الخدمة لمرحلة في الصف، وبيقول للمستخدم حاجة واحدة واضحة.
  void _applyInstallState(ApkUpdateState? state) {
    final phase = state?.phase ?? 'idle';
    setState(() {
      _installingUpdate = false;
      _updateProgress = null;
      switch (phase) {
        case 'installing':
          _installStage = UpdateInstallStage.ready;
          _installError = 'النسخة جاهزة. كمّل التثبيت من شاشة أندرويد.';
        case 'permission':
          _installStage = UpdateInstallStage.permission;
          _installError = null;
        case 'done':
          _installStage = UpdateInstallStage.idle;
          _installError = null;
        default:
          _installStage = UpdateInstallStage.failed;
          _installError = state?.error ?? 'النسخة اللي نزلت مش كاملة.';
      }
    });
    switch (phase) {
      case 'done':
        _snack('التحديث جاهز.');
      case 'permission':
        _snack('التطبيق محتاج إذن تثبيت التطبيقات.');
      case 'installing':
        break;
      default:
        _snackRetry(_installError ?? 'التثبيت وقف.');
    }
  }

  /// بيكمّل تثبيت النسخة اللي نزلت خلاص، من غير أي تنزيل جديد.
  ///
  /// ده اللي بيتنادى لما يرجع من شاشة السماح، ولما يدوس «تثبيت» في الصف.
  Future<void> _resumeInstall() async {
    final status = await _updateDownloader.installCached();
    if (!mounted) return;
    switch (status) {
      case 'installing':
        setState(() {
          _installStage = UpdateInstallStage.ready;
          _installError = 'النسخة جاهزة. كمّل التثبيت من شاشة أندرويد.';
        });
        _snack('التثبيت شغّال. كمّل من شاشة أندرويد.');
      case 'permission':
        setState(() {
          _installStage = UpdateInstallStage.permission;
          _installError = null;
        });
        _snack('التطبيق محتاج إذن تثبيت التطبيقات. سمّح من الشاشة اللي فتحت.');
      case 'missing':
        // الملف مش موجود (اتمسح من كاش النظام مثلًا): هنا بس بننزّل من جديد.
        _snack('النسخة مش موجودة، هنزّلها من جديد.');
        await _installUpdate();
      default:
        setState(() {
          _installStage = UpdateInstallStage.failed;
          _installError = 'مقدرتش أفتح شاشة التثبيت.';
        });
        _snackRetry('مقدرتش أفتح شاشة التثبيت.');
    }
  }

  void _clearHistory() {
    setState(_downloads.clear);
    _storage.clearHistory();
    _snack('اتمسح السجل. الملفات على الجهاز زي ما هي.');
  }

  @override
  Widget build(BuildContext context) {
    // لحد ما الإعدادات ترجع من الجهاز: شاشة داكنة سادة، من غير أي محتوى.
    if (!_ready) {
      return const ColoredBox(color: Color(0xFF0B0C0E));
    }
    // أول تشغيل: صفحة الترحيب لوحدها، ومن غير شاشة تمويه قبلها.
    if (_welcomePending) {
      return WelcomePage(
        onDone: () {
          setState(() {
            _welcomePending = false;
            _veilVisible = false;
          });
          _storage.markWelcomeDone();
          // أول تشغيل: بعد الترحيب. المشاركة اللي وصلت بتاخد الأولوية،
          // وبعدها الحافظة.
          if (_pendingShared != null) {
            _flushPendingShared();
          } else {
            unawaited(_checkClipboard(autoOpen: true));
          }
        },
      );
    }
    // بعد كده: شاشة التمويه في كل فتح، والتطبيق نفسه مموّه ورا النص والزرار.
    if (_veilVisible) {
      return PrayerVeil(
        child: _shell(),
        onDone: () {
          setState(() => _veilVisible = false);
          // الشاشة خلصت: دلوقتي بس بنبص على الحافظة، فمافيش حاجة بتأخّر
          // الفتح. ولو فيه مشاركة مستنية، هي اللي بتفتح الأول.
          if (_pendingShared != null) {
            _flushPendingShared();
          } else {
            unawaited(_checkClipboard(autoOpen: true));
          }
        },
      );
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeShowUpdatePrompt(),
    );
    return _shell();
  }

  /// سطر الانتظار اللي بيغطي الشاشة دلوقتي: بحث شغّال، أو رابط بيتحوّل لكارت.
  /// مسار الفحص اللي بيفتح الشيت أو بيشغّل ليه بلوكه لوحده (بنجهّز الفيديو)،
  /// فمابنغلفهوش مرتين.
  /// «إلغاء» في انتظار البحث: النتيجة اللي جاية بعد كده بتتجاهل، والمحرك
  /// بيتلغي لو كان هو اللي شغّال.
  void _cancelSearch() {
    _searchGeneration++;
    unawaited(_service.cancelProbe());
    if (!mounted) return;
    setState(() {
      _searching = false;
      _searchMore = false;
    });
  }

  /// أي تفاصيل بتتحط في التقرير بتمر من هنا: بتشيل الروابط الحسّاسة
  /// (التوقيع/الانتهاء/الكوكيز) وبتتقص عند ٤٠٠ حرف. سطر تقرير فيه توقيع
  /// يوتيوب = تسريب، ومحدش بيقدر يشيله بعد ما اتبعت.
  String _redact(String text) => redactText(text, limit: 400);

  String? get _waitingLabel {
    if (_searching) return 'استنى شوية… بندوّر على الفيديوهات';
    if (_probing && !_prepareOverlayOpen) return 'استنى شوية… بنجيب الفيديو';
    return null;
  }

  /// جسم التطبيق. مطلوب لوحده عشان شاشة التمويه تبنيه ورا الـblur.
  Widget _shell() {
    final activeCount = _downloads.where((item) => item.isActive).length;
    // الشاشات بتتبني مرة واحدة لكل بناء للتطبيق، وتبديل التاب بيغيّر
    // الفهرس بس. Flutter بيتخطى إعادة بناء الابن اللي ويدجته هي هي، فالدوسة
    // على تاب مابتعيدش بناء التلات شاشات زي الأول.
    final screens = <Widget>[
      HomeScreen(
        folders: _folders,
        mediaUrl: _lastUrl,
        clipboardOffer: _clipboardOffer,
        onUseClipboard: () {
          final offer = _clipboardOffer;
          setState(() => _clipboardOffer = null);
          if (offer != null) {
            _returnHome();
            _setUrl(offer);
            _showInBox(offer);
            _probe(offer);
          }
        },
        onDismissClipboard: () => setState(() => _clipboardOffer = null),
        media: _media,
        probing: _probing,
        error: _error,
        onRetryError: _retryErrorProbe,
        onUrlChanged: _setUrl,
        onFetch: _submit,
        onStartDownload: _startDownload,
        folder: _folder,
        onFolderTap: () => setState(() => _folder = 'Download/Safi'),
        onOpenDownloads: () => _tab.value = 1,
        isDemo: _service.isDemo,
        onOpenSite: _openSite,
        onAudioMode: () => _openQualitySheet(preferAudio: true),
        // زرار الجودة بيفحص الأول: الشيت بيتفتح على جودات حقيقية،
        // مش على هيكل متحرك من غير أي فحص شغّال.
        onChooseQuality: _chooseQualityFromCard,
        onOpenBrowser: () => _openBrowser(),
        updateAvailable:
            _updateStatus == UpdateCheckStatus.available && _updateInfo != null,
        updateVersion: _updateInfo?.versionCode.toString(),
        onUpdate: _installUpdate,
        onOpenSettings: () {
          _tab.value = 2;
          setState(() => _updateFocusToken++);
        },
        onSearch: () => setState(() {
          _media = null;
          _mediaNotifier.value = null;
          _error = null;
          _searchResults = <SearchResult>[];
        }),
        searching: _searching,
        searchResults: _searchResults,
        searchQuery: _searchQuery,
        onYoutubeTab: _focusSearch,
        searchFocus: _searchFocus,
        searchText: _searchText,
        recentSearches: _recentSearches,
        onPickResult: _playResult,
        onDownloadResult: _downloadResult,
        busyResultId: _busyResultId,
        onLoadMore: _loadMoreResults,
        loadingMore: _searchMore,
        resultsDone: _searchDone,
        selectedIds: _selectedResults,
        selecting: _selectingResults,
        onToggleSelect: _toggleResultSelection,
        onEnterSelection: _enterResultSelection,
        onExitSelection: _exitResultSelection,
        onDownloadSelected: _downloadSelectedResults,
        onSelectAllResults: _selectAllResults,
        onPlayMedia: _playMedia,
        onPrepareWatch: prepareForWatch,
      ),
      ValueListenableBuilder<int>(
        valueListenable: _downloadTick,
        builder: (context, _, _) => DownloadsScreen(
          folders: _folders,
          items: _sortedDownloads,
          onCancel: _cancelDownload,
          onRemove: _removeDownload,
          onRetry: _retry,
          onOpen: _openItem,
          onOpenSubtitle: _openSubtitleFile,
          onOverrideNetwork: _overrideMobileFor,
          onOpenTranscript: (item) => unawaited(_openTranscript(item)),
          onDismissMissing: (item) {
            // العلامة بتتشال بالكامل (مش بتتحول لـfalse بس): الفحص هيعيدها
            // لو الملف لسه مش موجود، والمستخدم شافها مرة وقال «شيلها».
            setState(() => item.missingOnDevice = false);
            _persistHistory();
            PlayTrace.instance.log(
              'VAULT_PRUNE',
              fields: <String, String>{
                'action': 'dismiss_missing',
                'id': item.id,
                'path': (item.savedPath ?? '').length > 60
                    ? '…${(item.savedPath ?? '').substring((item.savedPath ?? '').length - 60)}'
                    : (item.savedPath ?? ''),
              },
            );
          },
          // زرار الـPDF بيفتح المجلد اللي الملف فيه، مش رسالة وبس.
          onExportPdf: (item) =>
              unawaited(_exportSubtitlePdf(item, openFolder: true)),
          onShare: _shareItem,
          onOpenFolder: _openFolder,
          onPause: _pauseDownload,
          onResume: _resumeDownload,
          onMoveUp: (item) => _moveQueued(item, -1),
          onMoveDown: (item) => _moveQueued(item, 1),
          onSubtitle: _pickSubtitleFor,
          onConvertAudio: (item) => unawaited(_convertToAudio(item)),
          onVault: (item) => unawaited(_moveToVault(item)),
          canMoveUp: (item) => _queue.canMoveUp(_downloads, item),
          canMoveDown: (item) => _queue.canMoveDown(_downloads, item),
        ),
      ),
      SettingsScreen(
        folders: _folders,
        wifiOnly: _wifiOnly,
        defaultQuality: _defaultQuality,
        onDownloadSettings: () => _openDownloadSettings(),
        onOpenSafiFolder: () => unawaited(_openSafiFolder()),
        onVault: () => unawaited(_openVault()),
        onWifiOnly: (value) {
          setState(() => _wifiOnly = value);
          _persistSettings();
        },
        clipboardDetection: _clipboardDetection,
        onClipboardDetection: (value) {
          setState(() => _clipboardDetection = value);
          _persistSettings();
        },
        engine: _engine,
        appVersion: _appVersion,
        updateFocusToken: _updateFocusToken,
        updateStatus: _updateStatus,
        updateInfo: _updateInfo,
        updateError: _updateError,
        installingUpdate: _installingUpdate,
        updateProgress: _updateProgress,
        installerPending: _installerPending,
        onInstallUpdate: _installUpdate,
        installStage: _installStage,
        installError: _installError,
        onResumeInstall: _resumeInstall,
        onOpenAdmin: _openAdmin,
        engineVersion: _engineVersion,
        engineUpdatedAt: _engineUpdatedAt,
        updatingEngine: _updatingEngine,
        onUpdateEngine: _updateEngine,
        onDefaultQuality: (value) {
          setState(() => _defaultQuality = value);
          _persistSettings();
        },
        onClearHistory: _clearHistory,
      ),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            ValueListenableBuilder<int>(
              valueListenable: _tab,
              builder: (context, index, _) =>
                  IndexedStack(index: index, children: screens),
            ),
            // انتظار البحث أو تحويل الرابط: بلوك مموّه في نص الشاشة،
            // بيقفل لوحده أول ما الإجابة توصل أو الطلب يفشل برسالته.
            if (_waitingLabel != null)
              Positioned.fill(
                child: WaitingOverlay(
                  label: _waitingLabel!,
                  onCancel: _searching ? _cancelSearch : _cancelPreparing,
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: ValueListenableBuilder<int>(
        valueListenable: _tab,
        builder: (context, index, _) => SafiBottomNav(
          index: index,
          activeCount: activeCount,
          onChanged: (next) => _tab.value = next,
        ),
      ),
    );
  }
}

class SafiBottomNav extends StatelessWidget {
  const SafiBottomNav({super.key, 
    required this.index,
    required this.activeCount,
    required this.onChanged,
    this.updateAvailable = false,
  });

  final int index;
  final int activeCount;
  final ValueChanged<int> onChanged;

  /// فيه تحديث؟ نقطة صغيرة على أيقونة الإعدادات، لحد ما المستخدم يشوفه.
  final bool updateAvailable;

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        icon: Icons.file_download_outlined,
        active: Icons.file_download,
        label: 'تنزيل',
      ),
      (
        icon: Icons.video_library_outlined,
        active: Icons.video_library,
        label: 'المكتبة',
      ),
      (
        icon: Icons.settings_outlined,
        active: Icons.settings,
        label: 'الإعدادات',
      ),
    ];
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xEB0C0E0D),
        border: Border(top: BorderSide(color: SafiColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onChanged(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Badge(
                          isLabelVisible:
                              (i == 1 && activeCount > 0) ||
                              (i == 2 && updateAvailable),
                          backgroundColor: SafiColors.gold,
                          label: Text(
                            i == 1 && activeCount > 0 ? '$activeCount' : '',
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 9,
                            ),
                          ),
                          child: Icon(
                            index == i ? items[i].active : items[i].icon,
                            size: 21,
                            color: index == i
                                ? SafiColors.gold
                                : SafiColors.muted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].label,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: index == i
                                ? SafiColors.gold
                                : SafiColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شكل شاشة التمويه.
enum VeilStyle {
  /// النص فوق في النص الأعلى، والزرار في النص تحت (قريب من الإبهام).
  topAndBottom,

  /// كارت زجاجي في نص الشاشة، النص والزرار جوّه.
  glassCard,

  /// أبسط شكل: سطر صغير فوق، وزرار دايرة كبير في النص.
  minimalCircle,
}

/// شاشة التمويه: شاشة التطبيق نفسها مموّهة، وفوقها جملة وزرار «صليت».
///
/// مفيش زخرفة ولا شاشة تانية: المستخدم شايف تطبيقه بس مموّه ومظلّل، زي قفل.
/// المحتوى اللي تحت مابيتفاعلش خالص، وزر الرجوع متعطّل.
class PrayerVeil extends StatelessWidget {
  const PrayerVeil({
    super.key,
    required this.child,
    required this.onDone,
    this.style = VeilStyle.glassCard,
    this.text = 'صلّي على النبي ﷺ',
  });

  final Widget child;
  final VoidCallback onDone;
  final VeilStyle style;
  final String text;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Material(
        color: Colors.transparent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // التطبيق الحقيقي تحت القفل: بيتبني وبيبان، بس مش بيتفاعل.
            IgnorePointer(child: child),
            BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 11, sigmaY: 11),
              child: Container(color: const Color(0x54000000)),
            ),
            switch (style) {
              VeilStyle.topAndBottom => _TopBottomVeil(
                text: text,
                onDone: onDone,
              ),
              VeilStyle.glassCard => _GlassCardVeil(text: text, onDone: onDone),
              VeilStyle.minimalCircle => _MinimalVeil(
                text: text,
                onDone: onDone,
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// النص فوق في النص الأعلى، والزرار في النص تحت.
class _TopBottomVeil extends StatelessWidget {
  const _TopBottomVeil({required this.text, required this.onDone});

  final String text;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 90, 28, 80),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _VeilText(text: text, size: 30),
            _PrayerButton(label: 'صليت', onTap: onDone),
          ],
        ),
      ),
    );
  }
}

/// كارت زجاجي في نص الشاشة، النص والزرار جوّه.
class _GlassCardVeil extends StatelessWidget {
  const _GlassCardVeil({required this.text, required this.onDone});

  final String text;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 34, 24, 28),
                decoration: BoxDecoration(
                  color: const Color(0x2EFFFFFF),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: const Color(0x33FFFFFF)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _VeilText(text: text, size: 27),
                    const SizedBox(height: 30),
                    _PrayerButton(label: 'صليت', onTap: onDone),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// أبسط شكل: سطر صغير فوق، وزرار دايرة كبير في النص.
class _MinimalVeil extends StatelessWidget {
  const _MinimalVeil({required this.text, required this.onDone});

  final String text;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 34),
              child: _VeilText(text: text, size: 18, weight: FontWeight.w600),
            ),
          ),
          Center(
            child: GestureDetector(
              onTap: onDone,
              child: Container(
                width: 156,
                height: 156,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFF3CE7A), Color(0xFFCFA23C)],
                  ),
                  border: Border.all(color: const Color(0x66FFF3D0)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFD2A94A).withValues(alpha: 0.26),
                      blurRadius: 34,
                      spreadRadius: 2,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Text(
                  'صليت',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: Color(0xFF1A1206),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// نص التمويه: تدرّج ذهبي هادي ووزن متوسط.
class _VeilText extends StatelessWidget {
  const _VeilText({
    required this.text,
    required this.size,
    this.weight = FontWeight.w700,
  });

  final String text;
  final double size;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF6DFA6), Color(0xFFD2A94A)],
      ).createShader(bounds),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          // العائلة بتتحدد بالنص: شاشة التمويه مالهاش Material فوقها، فلو
          // اعتمدنا على الافتراضي ممكن الحروف تطلع مربعات.
          fontFamily: 'Noto Sans Arabic',
          fontFamilyFallback: kFontFallback,
          fontSize: size,
          height: 1.6,
          fontWeight: weight,
          letterSpacing: 0.3,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// زرار ذهبي: تدرّج، حدود ناعمة، وظل خفيف.
class _PrayerButton extends StatelessWidget {
  const _PrayerButton({required this.onTap, this.label = 'صليت'});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD2A94A).withValues(alpha: 0.22),
            blurRadius: 28,
            spreadRadius: 1,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(99),
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF3CE7A), Color(0xFFCFA23C)],
            ),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: const Color(0x66FFF3D0)),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(99),
            child: Container(
              width: 230,
              height: 58,
              alignment: Alignment.center,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: Color(0xFF1A1206),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// صفحة الترحيب: مرة واحدة في العمر، بعد «صليت» في أول تشغيل.
///
/// كلام بسيط من غير أي مصطلح تقني: التطبيق بيعمل إيه، وزرار واحد.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return _OrnamentedBackdrop(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _VeilText(text: 'أهلًا بيك في صافي', size: 26),
            const SizedBox(height: 22),
            Text(
              'حاجة واحدة بس: بتلصق الرابط، وصافي بينزّلها على جهازك.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Noto Sans Arabic',
                fontFamilyFallback: kFontFallback,
                fontSize: 14,
                height: 1.9,
                fontWeight: FontWeight.w400,
                color: Colors.white.withValues(alpha: 0.82),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'وتقدر تختار الجودة اللي تعجبك قبل ما تبدأ.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Noto Sans Arabic',
                fontFamilyFallback: kFontFallback,
                fontSize: 14,
                height: 1.9,
                fontWeight: FontWeight.w400,
                color: Colors.white.withValues(alpha: 0.62),
              ),
            ),
            const SizedBox(height: 34),
            _PrayerButton(label: 'يلا نبدأ', onTap: onDone),
          ],
        ),
      ),
    );
  }
}

/// خلفية صفحة الترحيب: تدرّج داكن، نقش هندسي خفيف، وإطار ذهبي رفيع.
class _OrnamentedBackdrop extends StatelessWidget {
  const _OrnamentedBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0B0C0E),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.25),
                radius: 1.15,
                colors: [Color(0xFF1C1810), Color(0xFF0B0C0E)],
              ),
            ),
          ),
          CustomPaint(painter: const _PatternPainter()),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.95,
                colors: [
                  Color(0x000B0C0E),
                  Color(0x000B0C0E),
                  Color(0xB30B0C0E),
                ],
                stops: [0, 0.55, 1],
              ),
            ),
          ),
          SafeArea(child: Center(child: child)),
        ],
      ),
    );
  }
}

/// نقش هندسي إسلامي خفيف: نجمة ثمانية في شبكة، بخطوط ذهبية باهتة.
class _PatternPainter extends CustomPainter {
  const _PatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = SafiColors.gold.withValues(alpha: 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    final faint = Paint()
      ..color = SafiColors.gold.withValues(alpha: 0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const tile = 92.0;
    final outer = tile * 0.40;
    final inner = tile * 0.22;
    for (double y = -tile; y < size.height + tile; y += tile) {
      for (double x = -tile; x < size.width + tile; x += tile) {
        final center = Offset(x + tile / 2, y + tile / 2);
        for (final rotation in const [0.0, math.pi / 4]) {
          final path = Path();
          for (var i = 0; i < 4; i++) {
            final angle = rotation + i * math.pi / 2;
            final point = Offset(
              center.dx + outer * math.cos(angle),
              center.dy + outer * math.sin(angle),
            );
            if (i == 0) {
              path.moveTo(point.dx, point.dy);
            } else {
              path.lineTo(point.dx, point.dy);
            }
          }
          path.close();
          canvas.drawPath(path, stroke);
        }
        final octagon = Path();
        for (var i = 0; i < 8; i++) {
          final angle = i * math.pi / 4 + math.pi / 8;
          final point = Offset(
            center.dx + inner * math.cos(angle),
            center.dy + inner * math.sin(angle),
          );
          if (i == 0) {
            octagon.moveTo(point.dx, point.dy);
          } else {
            octagon.lineTo(point.dx, point.dy);
          }
        }
        octagon.close();
        canvas.drawPath(octagon, faint);
      }
    }
    final frame = Paint()
      ..color = SafiColors.gold.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const inset = 14.0;
    canvas.drawRect(
      Rect.fromLTWH(
        inset,
        inset,
        size.width - inset * 2,
        size.height - inset * 2,
      ),
      frame,
    );
  }

  @override
  bool shouldRepaint(covariant _PatternPainter oldDelegate) => false;
}

/// شاشة صغيرة وهو بيجهّز النسخة اللي هتتشغّل: النسبة، أو كلمة بسيطة لو
/// المحرك مابيرجّعش نسبة.
class _PreparingDialog extends StatelessWidget {
  const _PreparingDialog({required this.percent, this.onCancel});

  final ValueNotifier<double?> percent;

  /// إلغاء حقيقي: بيقتل العملية في المحرك، مش بيقفل البلوك ويسيبها.
  final Future<void> Function()? onCancel;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF14161A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onCancel != null)
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  onTap: () {
                    onCancel!();
                    Navigator.of(context).pop();
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: SafiColors.muted,
                    ),
                  ),
                ),
              ),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: SafiColors.gold,
              ),
            ),
            const SizedBox(height: 14),
            ValueListenableBuilder<double?>(
              valueListenable: percent,
              builder: (context, value, _) => Text(
                watchPrepareLabel(value),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: SafiColors.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
