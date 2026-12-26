import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'models/models.dart';
import 'screens/downloads_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'services/app_launcher.dart';
import 'services/storage_service.dart';
import 'services/url_validator.dart';
import 'services/ytdlp_service.dart';
import 'theme/app_theme.dart';
import 'theme/pattern_background.dart';
import 'widgets/format_sheet.dart';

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
  StreamSubscription<Map<String, dynamic>>? _progressSub;
  Timer? _demoTimer;

  int _tab = 0;
  bool _probing = false;
  MediaInfo? _media;
  String? _error;
  String _folder = 'Download/Safi';
  final List<DownloadItem> _downloads = <DownloadItem>[];

  bool _wifiOnly = true;
  bool _blockSites = true;
  bool _islamicBackground = true;
  bool _clipboardDetection = false;
  String _defaultQuality = '1080p';
  EngineStatus? _engine;
  String? _lastClipboardUrl;
  String? _engineVersion;
  DateTime? _engineUpdatedAt;
  bool _updatingEngine = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _progressSub = _service.progress.listen(_onProgress);
    _restore();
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
    final engineVersion = await _storage.loadEngineVersion();
    final engineUpdatedAt = await _storage.loadEngineUpdateDate();
    if (!mounted) return;
    setState(() {
      _folder = settings.folder;
      _defaultQuality = settings.defaultQuality;
      _wifiOnly = settings.wifiOnly;
      _blockSites = settings.blockSites;
      _islamicBackground = settings.islamicBackground;
      _clipboardDetection = settings.clipboardDetection;
      _engineVersion = engineVersion;
      _engineUpdatedAt = engineUpdatedAt;
      _downloads
        ..clear()
        ..addAll(history);
    });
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
        blockSites: _blockSites,
        islamicBackground: _islamicBackground,
        clipboardDetection: _clipboardDetection,
      ),
    );
  }

  void _onProgress(Map<String, dynamic> event) {
    final jobId = event['jobId'] as String?;
    if (jobId == null) return;
    final index = _downloads.indexWhere((item) => item.id == jobId);
    if (index == -1) return;
    // المستخدم ألغى: أي حدث بييجي بعد كده من المحرك مابيغيّرش الحالة.
    if (_downloads[index].phase == DownloadPhase.cancelled) return;
    setState(() {
      final item = _downloads[index];
      item.percent = (event['percent'] as num?)?.toDouble() ?? item.percent;
      item.speedBytesPerSecond = (event['speed'] as num?)?.toDouble();
      item.etaSeconds = (event['eta'] as num?)?.toInt();
      final status = event['status'] as String?;
      if (status == 'done') {
        item.phase = DownloadPhase.done;
        item.percent = 100;
      } else if (status == 'error') {
        item.phase = DownloadPhase.failed;
        item.message = event['message'] as String?;
      }
    });
    final phase = _downloads[index].phase;
    if (phase != DownloadPhase.running) _persistHistory();
  }

  Future<void> _probe(String url) async {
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
    setState(() {
      _probing = true;
      _error = null;
    });
    try {
      final media = await _service.probe(url, blockSites: _blockSites);
      if (!mounted) return;
      setState(() => _media = media);
    } on YtdlpUnavailable catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _probing = false);
    }
  }

  Future<void> _startDownload(FormatOption option) async {
    final media = _media;
    if (media == null) return;
    final item = DownloadItem(
      id: 'pending-${DateTime.now().microsecondsSinceEpoch}',
      title: media.title,
      label: option.kind == FormatKind.audio ? '${option.label} · صوت' : '${option.label} · MP4',
      phase: DownloadPhase.running,
      isDemo: media.isDemo,
    );
    setState(() => _downloads.insert(0, item));
    _persistHistory();

    if (media.isDemo) {
      _simulateProgress(item);
      return;
    }
    try {
      final jobId = await _service.startDownload(
        url: _lastUrl,
        option: option,
        folder: _folder,
        wifiOnly: _wifiOnly,
        blockSites: _blockSites,
      );
      setState(() => item.id = jobId);
    } on YtdlpUnavailable catch (error) {
      setState(() {
        item.phase = DownloadPhase.failed;
        item.message = error.message;
      });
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
    });
  }

  String _lastUrl = '';

  void _setUrl(String url) => _lastUrl = url;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(fontSize: 12.5)),
          backgroundColor: const Color(0xFF1B1C1F),
          behavior: SnackBarBehavior.floating,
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

  void _clearHistory() {
    setState(_downloads.clear);
    _storage.clearHistory();
    _snack('اتمسح السجل. الملفات على الجهاز زي ما هي.');
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _downloads.where((item) => item.isActive).length;
    return PatternBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _tab,
            children: [
              HomeScreen(
                media: _media,
                probing: _probing,
                error: _error,
                onUrlChanged: _setUrl,
                onFetch: _probe,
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
                }),
              ),
              DownloadsScreen(
                items: _downloads,
                onCancel: _cancelDownload,
                onRemove: _removeDownload,
              ),
              SettingsScreen(
                folder: _folder,
                wifiOnly: _wifiOnly,
                blockSites: _blockSites,
                islamicBackground: _islamicBackground,
                defaultQuality: _defaultQuality,
                onWifiOnly: (value) {
                  setState(() => _wifiOnly = value);
                  _persistSettings();
                },
                onBlockSites: (value) {
                  setState(() => _blockSites = value);
                  _persistSettings();
                },
                onIslamicBackground: (value) {
                  setState(() => _islamicBackground = value);
                  _persistSettings();
                },
                clipboardDetection: _clipboardDetection,
                onClipboardDetection: (value) {
                  setState(() => _clipboardDetection = value);
                  _persistSettings();
                },
                engine: _engine,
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
        bottomNavigationBar: _BottomNav(
          index: _tab,
          activeCount: activeCount,
          onChanged: (index) => setState(() => _tab = index),
        ),
      ),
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
