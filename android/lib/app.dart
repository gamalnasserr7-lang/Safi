import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'models/models.dart';
import 'screens/downloads_screen.dart';
import 'screens/first_run_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'services/app_launcher.dart';
import 'services/queue_manager.dart';
import 'services/share_service.dart';
import 'services/storage_service.dart';
import 'services/update_service.dart';
import 'services/url_validator.dart';
import 'services/ytdlp_service.dart';
import 'theme/app_theme.dart';
import 'widgets/format_sheet.dart';
import 'widgets/playlist_sheet.dart';

class SafiApp extends StatelessWidget {
  const SafiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'صافي',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child ?? const SizedBox.shrink()),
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
  final StorageService _storage = StorageService();
  final ShareService _share = ShareService();
  StreamSubscription<Map<String, dynamic>>? _progressSub;
  Timer? _demoTimer;

  int _tab = 0;
  bool _probing = false;
  MediaInfo? _media;
  String? _error;
  String _folder = 'Download/Safi';
  SaveFolders _folders = SaveFolders.fallback;
  final List<DownloadItem> _downloads = <DownloadItem>[];

  /// الطابور: بيحدد مين يبدأ ومين يستنى، وبيرتّب اللي في الانتظار.
  late final QueueManager _queue = QueueManager(onStart: _startQueued, limit: _concurrency);
  int _concurrency = 1;

  bool _wifiOnly = true;
  bool _clipboardDetection = false;
  String _defaultQuality = '1080p';
  EngineStatus? _engine;
  String? _lastClipboardUrl;
  bool _onboardingDone = true;
  bool _searching = false;
  List<SearchResult> _searchResults = <SearchResult>[];
  String? _engineVersion;
  DateTime? _engineUpdatedAt;
  bool _updatingEngine = false;
  String _appVersion = '';
  UpdateCheckStatus _updateStatus = UpdateCheckStatus.idle;
  UpdateInfo? _updateInfo;
  String? _updateError;
  bool _installingUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _progressSub = _service.progress.listen(_onProgress);
    _restore();
    // المشاركة من تطبيق تاني: التطبيق ممكن يفتح بيها، أو تستقبلها وهو شغّال.
    _share.listen(_handleShared);
    _share.initialText().then((text) {
      if (text != null && text.isNotEmpty) _handleShared(text);
    });
    // فحص المحرك مرة واحدة عند البدء: نتيجته بتظهر في الإعدادات، وفشله
    // ما بيكسرش التطبيق.
    _service.engineCheck().then((status) {
      if (mounted) setState(() => _engine = status);
    });
  }

  /// بترجّع السجل والإعدادات من الجهاز قبل أي حاجة تانية، عشان القائمة
  /// ماتبدأش فاضية كل مرة التطبيق يتقفل.
  Future<void> _restore() async {
    final settings = await _storage.loadSettings();
    final hadSettings = await _storage.hasSettings();
    final history = await _storage.loadHistory();
    final appVersion = await _service.appVersionName();
    final onboardingDone = await _storage.isOnboardingDone();
    final engineVersion = await _storage.loadEngineVersion();
    final engineUpdatedAt = await _storage.loadEngineUpdateDate();
    final folders = await _service.saveFolders();
    if (!mounted) return;
    setState(() {
      _folder = settings.folder;
      _defaultQuality = settings.defaultQuality;
      _wifiOnly = settings.wifiOnly;
      _clipboardDetection = settings.clipboardDetection;
      _concurrency = settings.concurrency;
      _queue.limit = settings.concurrency;
      _folders = folders;
      _appVersion = appVersion;
      _onboardingDone = onboardingDone;
      _engineVersion = engineVersion;
      _engineUpdatedAt = engineUpdatedAt;
      _downloads
        ..clear()
        ..addAll(history);
    });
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
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progressSub?.cancel();
    _demoTimer?.cancel();
    super.dispose();
  }

  /// كشف الروابط في الحافظة عند الرجوع للتطبيق. اختياري، ومقفول افتراضيًا.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkClipboard();
  }

  Future<void> _checkClipboard() async {
    if (!_clipboardDetection || !mounted) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (text == null || text.isEmpty) return;
      if (text == _lastClipboardUrl) return;
      if (!UrlValidator.isAllowed(text)) return;
      _lastClipboardUrl = text;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('فيه رابط في الحافظة. تحب أستخدمه؟', style: TextStyle(fontSize: 12.5)),
            backgroundColor: const Color(0xFF1B1C1F),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 8),
            action: SnackBarAction(
              label: 'استخدمه',
              textColor: SafiColors.gold,
              onPressed: () {
                _setUrl(text);
                _probe(text);
              },
            ),
          ),
        );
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
        concurrency: _concurrency,
      ),
    );
  }

  /// بيحرّك الطابور خطوة: بيبدأ اللي دوره، وبعدها بيحفظ.
  void _pumpQueue() {
    _queue.pump(_downloads);
    if (mounted) setState(() {});
    _persistHistory();
  }

  /// ترتيب العرض: الشغّال الأول، وبعده اللي في الانتظار بترتيب الطابور،
  /// وبعده المتوقف مؤقتًا، وفي الآخر اللي خلص (الأحدث فوق).
  List<DownloadItem> get _sortedDownloads {
    final live = <DownloadItem>[];
    final finished = <DownloadItem>[];
    for (final item in _downloads) {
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
    finished.sort((a, b) => _downloads.indexOf(b).compareTo(_downloads.indexOf(a)));
    return <DownloadItem>[...live, ...finished];
  }

  /// تحريك عنصر في الطابور خطوة لفوق أو لتحت.
  void _moveQueued(DownloadItem item, int delta) {
    if (!_queue.move(_downloads, item, delta)) return;
    setState(() {});
    _persistHistory();
  }

  /// عدد التنزيلات في نفس الوقت: بيتحفظ، ولو الرقم زاد الطابور بيبدأ
  /// العناصر اللي مستنية على طول.
  void _setConcurrency(int value) {
    setState(() => _concurrency = value);
    _queue.limit = value;
    _persistSettings();
    _pumpQueue();
  }

  /// بيتنادى من الطابور لما عنصر يبقى دوره. العنصر بيكون بقى `running`.
  ///
  /// لو العنصر ليه مجلد تنزيل مؤقت من محاولة قبل كده، بنكمّل منه بـ
  /// `--continue` بدل ما نبدأ من الأول.
  void _startQueued(DownloadItem item) {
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

  void _onProgress(Map<String, dynamic> event) {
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
      setState(() => adopted.id = jobId);
      _persistHistory();
    }
    final item = _downloads[index];
    final status = event['status'] as String?;

    // المستخدم أوقف أو ألغى (من التطبيق أو من زرار الإشعار): الحالة بتفضل
    // زي ما هي، بس المكان اللي فضل فاضي في الطابور بيتفتح للي بعده.
    if (item.phase == DownloadPhase.cancelled || item.phase == DownloadPhase.paused) {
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

    setState(() {
      item.percent = (event['percent'] as num?)?.toDouble() ?? item.percent;
      item.speedBytesPerSecond = (event['speed'] as num?)?.toDouble();
      item.etaSeconds = (event['eta'] as num?)?.toInt();
      if (status == 'done') {
        item.phase = DownloadPhase.done;
        item.percent = 100;
        final files = event['files'];
        if (files is List && files.isNotEmpty && files.first is String) {
          item.savedPath = files.first as String;
        }
      } else if (status == 'error') {
        item.phase = DownloadPhase.failed;
        item.message = event['message'] as String?;
      } else if (status == 'cancelled') {
        item.phase = DownloadPhase.cancelled;
        item.speedBytesPerSecond = null;
        item.etaSeconds = null;
      } else if (status == 'paused') {
        item.phase = DownloadPhase.paused;
        item.speedBytesPerSecond = null;
        item.etaSeconds = null;
      }
    });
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
        onNext: (items) => _pickPlaylistQuality(items),
      );
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  /// جودة واحدة لكل عناصر القائمة: بنفحص أول عنصر عشان الشيت يبقى فيه
  /// الجودات الحقيقية، وبعدها بنضيف الكل للطابور بنفس الاختيار.
  Future<void> _pickPlaylistQuality(List<PlaylistItem> items) async {
    if (items.isEmpty) return;
    setState(() => _probing = true);
    try {
      final media = await _service.probe(items.first.url);
      if (!mounted) return;
      setState(() => _media = media);
      await showFormatSheet(
        context: context,
        media: media,
        folder: _folder,
        folders: _folders,
        onStart: (option, extras) => _enqueuePlaylist(items, option, extras),
      );
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      _snack(error.message);
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  /// إضافة عناصر القائمة للطابور بجودة واحدة. كل عنصر بياخد مجلد تنزيل
  /// مؤقت لوحده، فالتنضيف بعد كل عنصر بيحصل لوحده.
  void _enqueuePlaylist(
    List<PlaylistItem> items,
    FormatOption option,
    List<DownloadOption> extras,
  ) {
    final label = option.kind == FormatKind.audio ? '${option.label} · صوت' : '${option.label} · MP4';
    setState(() {
      for (final item in items) {
        _downloads.add(DownloadItem(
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
          extras: extras,
        ));
      }
      _tab = 1;
    });
    _persistHistory();
    _pumpQueue();
    _snack('اتضاف ${items.length} للطابور.');
  }

  /// نص جاي من «مشاركة»: بنطلّع أول رابط منه، وبعد الفحص بنفتح شيت الجودة
  /// على طول عشان المستخدم مايعملش خطوة زيادة.
  void _handleShared(String text) {
    final url = firstUrlIn(text);
    if (url == null) {
      _snack('النص اللي اتبعت مفيهوش رابط.');
      return;
    }
    if (UrlValidator.problem(url) != null) {
      _snack('الرابط اللي اتبعت مش مسموح.');
      return;
    }
    _setUrl(url);
    _probe(url, openSheet: true);
  }

  /// زرار البحث: رابط يعني فحص، وكلام عادي يعني بحث جوّه صافي.
  Future<void> _submit(String input) async {
    final text = input.trim();
    if (text.isEmpty) return;
    if (UrlValidator.isAllowed(text)) {
      _setUrl(text);
      return _probe(text);
    }
    if (text.contains('://')) {
      setState(() => _error = UrlValidator.problem(text));
      return;
    }
    return _search(text);
  }

  Future<void> _search(String query) async {
    setState(() {
      _searching = true;
      _error = null;
      _searchResults = <SearchResult>[];
      _media = null;
    });
    try {
      final results = await _service.search(query);
      if (!mounted) return;
      setState(() => _searchResults = results);
      if (results.isEmpty && mounted) _snack('مفيش نتائج للبحث ده.');
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _pickResult(SearchResult result) {
    _setUrl(result.url);
    _probe(result.url, openSheet: true);
  }

  Future<void> _probe(String url, {bool openSheet = false}) async {
    // الفحص بيحصل هنا كمان، مش بس في الكوتلن، عشان المستخدم يشوف السبب
    // فورًا من غير ما المحرك يشتغل أصلًا.
    final problem = UrlValidator.problem(url);
    if (problem != null) {
      setState(() {
        _probing = false;
        _error = problem;
      });
      return;
    }
    // playlist أو قناة: مسار تاني خالص، شيت اختيار وبعدها جودة واحدة للكل.
    if (UrlValidator.looksLikePlaylist(url)) {
      await _openPlaylist(url);
      return;
    }
    setState(() {
      _probing = true;
      _error = null;
    });
    try {
      final media = await _service.probe(url);
      if (!mounted) return;
      setState(() {
        _media = media;
        _searchResults = <SearchResult>[];
      });
      if (openSheet) await _openQualitySheet();
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  Future<void> _startDownload(FormatOption option, List<DownloadOption> extras) async {
    final media = _media;
    if (media == null) return;
    final item = DownloadItem(
      id: 'pending-${DateTime.now().microsecondsSinceEpoch}',
      title: media.title,
      label: option.kind == FormatKind.audio ? '${option.label} · صوت' : '${option.label} · MP4',
      phase: DownloadPhase.queued,
      isDemo: media.isDemo,
      url: _lastUrl,
      formatId: option.formatId,
      height: option.height,
      kind: option.kind,
      audioFormat: option.audioFormat,
      audioQuality: option.audioQuality,
      isAudio: option.kind == FormatKind.audio,
      expectedBytes: option.sizeBytes,
      extras: extras,
    );
    // العنصر بيتضاف في آخر القائمة، فترتيب القائمة هو ترتيب الطابور.
    setState(() => _downloads.add(item));
    _persistHistory();
    // الطابور بيقرر: لو فيه مكان بيبدأ فورًا، وإلا بيفضل «في الانتظار».
    _pumpQueue();
  }

  /// بينفّذ التنزيل لعنصر موجود بالفعل، سواء جديد أو بعد إعادة محاولة.
  Future<void> _run(DownloadItem item, FormatOption option, {bool resume = false}) async {
    if (item.isDemo) {
      _simulateProgress(item);
      return;
    }
    // مفتاح مجلد التنزيل المؤقت: بيتولد مرة واحدة ويفضل مع العنصر، عشان
    // التكميل يستخدم نفس المجلد.
    final stagingKey = item.stagingKey ?? DateTime.now().millisecondsSinceEpoch.toString();
    item.stagingKey = stagingKey;
    try {
      final jobId = await _service.startDownload(
        url: item.url ?? _lastUrl,
        option: option,
        folder: _folder,
        wifiOnly: _wifiOnly,
        expectedBytes: option.sizeBytes,
        stagingKey: stagingKey,
        resume: resume,
        extras: item.extras,
      );
      if (!mounted) return;
      setState(() => item.id = jobId);
      _persistHistory();
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() {
        item.phase = DownloadPhase.failed;
        item.message = error.message;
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
      item.id = 'pending-${DateTime.now().microsecondsSinceEpoch}';
      item.phase = DownloadPhase.queued;
      item.percent = 0;
      item.message = null;
      item.savedPath = null;
      item.speedBytesPerSecond = null;
      item.etaSeconds = null;
      // إعادة المحاولة بتبدأ من الأول: مجلد المحاولة الفاشلة فيه ملفات ناقصة،
      // و«--continue» عليها بيرجّع نفس الفشل أو ملف مقطوع.
      item.stagingKey = null;
    });
    _persistHistory();
    _pumpQueue();
  }

  /// فتح الملف اللي خلص.
  Future<void> _openItem(DownloadItem item) async {
    final path = item.savedPath;
    if (path == null || path.isEmpty) {
      _snack('مسار الملف مش معروف.');
      return;
    }
    final opened = await _service.openFile(path, isAudio: item.isAudio);
    if (!opened) _snack('مش لاقي الملف على الجهاز، يمكن اتمسح.');
  }

  /// فتح مجلد الملف في تطبيق الملفات: فيديو في Movies/Safi أو صوت في
  /// Music/Safi، حسب نوع العنصر.
  Future<void> _openFolder(DownloadItem item) async {
    final opened = await _service.openFolder(isAudio: item.isAudio);
    if (!opened) _snack('مش لاقي تطبيق على الجهاز يفتح المجلد.');
  }

  /// مشاركة الملف اللي خلص مع تطبيق تاني.
  Future<void> _shareItem(DownloadItem item) async {
    final path = item.savedPath;
    if (path == null || path.isEmpty) {
      _snack('مسار الملف مش معروف.');
      return;
    }
    final shared = await _service.shareFile(path, isAudio: item.isAudio);
    if (!shared) _snack('مش لاقي الملف على الجهاز، يمكن اتمسح.');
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

  void _setUrl(String url) => _lastUrl = url;

  void _snack(String message) {
    if (!mounted) return;
    // قصير وسريع: الرسالة بتظهر على طول، وبتقعد ١.٨ ثانية، وبتشيل اللي
    // قبلها بدل ما يستنى دوره.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(fontSize: 12.5)),
          backgroundColor: const Color(0xFF1B1C1F),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1800),
          elevation: 0,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
  }

  /// صف المواقع: بيفتح تطبيق الموقع لو مسجّل، وإلا المتصفح.
  Future<void> _openSite(String url) async {
    final opened = await AppLauncher.open(url);
    if (!opened) _snack('مش قادر أفتح الرابط ده على الجهاز.');
  }

  /// تبويب «الموسيقى» بيفتح شيت الجودة على الصوت جاهز.
  Future<void> _openQualitySheet({bool preferAudio = false}) async {
    final media = _media;
    if (media == null) {
      _snack('الصق رابط الأول، وبعدها اختار الجودة.');
      return;
    }
    await showFormatSheet(
      context: context,
      media: media,
      folder: _folder,
      folders: _folders,
      preferAudio: preferAudio,
      onStart: _startDownload,
    );
  }

  /// إلغاء تنزيل شغّال: الحالة بتتغيّر في الواجهة فورًا، وبعدها بنبلغ المحرك.
  /// لو المحرك رفض (العملية خلصت قبل الضغط) الحالة بتفضل «ملغي» ومفيش كراش.
  Future<void> _cancelDownload(DownloadItem item) async {
    if (!item.isActive) return;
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
    _pumpQueue();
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
      _snack(result.wasAlreadyCurrent
          ? 'المحرك محدّث بالفعل.'
          : 'اتحدّث المحرك${version == null ? '' : ' لـ$version'}.');
    } else {
      _snack('تعذّر تحديث المحرك: ${result.error ?? 'سبب غير معروف'}');
    }
  }

  /// نهاية شاشة أول تشغيل: بنحفظ الاختيارات ونعلّم إنها اتعرضت.
  Future<void> _finishOnboarding({required String quality, required bool clipboardDetection}) async {
    setState(() {
      _defaultQuality = quality;
      _clipboardDetection = clipboardDetection;
      _onboardingDone = true;
    });
    _persistSettings();
    await _storage.markOnboardingDone();
  }

  /// فحص التحديث من صفحة الإصدارات. لو الفحص فشل بنقول إنه فشل، مابنقولش
  /// إن التطبيق محدّث.
  Future<void> _checkForUpdate() async {
    setState(() {
      _updateStatus = UpdateCheckStatus.checking;
      _updateError = null;
    });
    final result = await UpdateService().check();
    if (!mounted) return;
    setState(() {
      _updateStatus = result.status;
      _updateInfo = result.info;
      _updateError = result.error;
    });
  }

  Future<void> _installUpdate() async {
    final info = _updateInfo;
    if (info == null || _installingUpdate) return;
    setState(() => _installingUpdate = true);
    final status = await _service.installApk(info.downloadUrl);
    if (!mounted) return;
    setState(() => _installingUpdate = false);
    switch (status) {
      case 'installing':
        _snack('التثبيت بدأ، اتبع الشاشة.');
      case 'permission':
        // النظام بيفتح شاشة السماح بنفسه، والتثبيت بيكمّل أول ما نرجع.
        _snack('اسمح لصافي بتثبيت التطبيقات، والتثبيت هيكمّل لوحده أول ما ترجع.');
      default:
        _snack('مش قادر أنزّل التحديث. جرّب من صفحة التحميل.');
    }
  }

  void _clearHistory() {
    setState(_downloads.clear);
    _storage.clearHistory();
    _snack('اتمسح السجل. الملفات على الجهاز زي ما هي.');
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _downloads.where((item) => item.isActive).length;
    return Scaffold(
        body: SafeArea(
          bottom: false,
          child: !_onboardingDone
              ? FirstRunScreen(
                  folders: _folders,
                  initialQuality: _defaultQuality,
                  initialClipboard: _clipboardDetection,
                  onFinish: _finishOnboarding,
                )
              : IndexedStack(
            index: _tab,
            children: [
              HomeScreen(
                folders: _folders,
                media: _media,
                probing: _probing,
                error: _error,
                onUrlChanged: _setUrl,
                onFetch: _submit,
                onStartDownload: _startDownload,
                folder: _folder,
                onFolderTap: () => setState(() => _folder = 'Download/Safi'),
                onOpenDownloads: () => setState(() => _tab = 1),
                isDemo: _service.isDemo,
                onOpenSite: _openSite,
                onAudioMode: () => _openQualitySheet(preferAudio: true),
                onMore: () => setState(() => _tab = 2),
                onSearch: () => setState(() {
                  _media = null;
                  _error = null;
                  _searchResults = <SearchResult>[];
                }),
                searching: _searching,
                searchResults: _searchResults,
                onPickResult: _pickResult,
              ),
              DownloadsScreen(
                folders: _folders,
                items: _sortedDownloads,
                onCancel: _cancelDownload,
                onRemove: _removeDownload,
                onRetry: _retry,
                onOpen: _openItem,
                onShare: _shareItem,
                onOpenFolder: _openFolder,
                onPause: _pauseDownload,
                onResume: _resumeDownload,
                onMoveUp: (item) => _moveQueued(item, -1),
                onMoveDown: (item) => _moveQueued(item, 1),
                canMoveUp: (item) => _queue.canMoveUp(_downloads, item),
                canMoveDown: (item) => _queue.canMoveDown(_downloads, item),
              ),
              SettingsScreen(
                folders: _folders,
                wifiOnly: _wifiOnly,
                defaultQuality: _defaultQuality,
                concurrency: _concurrency,
                onConcurrency: _setConcurrency,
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
                updateStatus: _updateStatus,
                updateInfo: _updateInfo,
                updateError: _updateError,
                installingUpdate: _installingUpdate,
                onCheckUpdate: _checkForUpdate,
                onInstallUpdate: _installUpdate,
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
            ],
          ),
        ),
        bottomNavigationBar: _onboardingDone ? _BottomNav(
          index: _tab,
          activeCount: activeCount,
          onChanged: (index) => setState(() => _tab = index),
        ) : null,
      );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.activeCount, required this.onChanged});

  final int index;
  final int activeCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    const items = [
      (icon: Icons.file_download_outlined, active: Icons.file_download, label: 'تنزيل'),
      (icon: Icons.video_library_outlined, active: Icons.video_library, label: 'المكتبة'),
      (icon: Icons.settings_outlined, active: Icons.settings, label: 'الإعدادات'),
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
                          isLabelVisible: i == 1 && activeCount > 0,
                          backgroundColor: SafiColors.gold,
                          label: Text('$activeCount', style: const TextStyle(color: Colors.black, fontSize: 9)),
                          child: Icon(
                            index == i ? items[i].active : items[i].icon,
                            size: 21,
                            color: index == i ? SafiColors.gold : SafiColors.muted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].label,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: index == i ? SafiColors.gold : SafiColors.muted,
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
