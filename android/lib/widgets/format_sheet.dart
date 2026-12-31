import 'dart:async';
import '../services/direct_download.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/download_options.dart';
import '../services/subtitles.dart';
import '../services/transcript_api.dart';
import '../services/text_only.dart';
import '../services/title_clean.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';
import 'busy_cancel.dart';
import 'safi_toggle.dart';
import 'mode_cards.dart';
import 'text_only_panel.dart';
import 'waiting_ring.dart';
import 'sheet_skeleton.dart';
import '../services/engine_errors.dart';

/// شيت اختيار الجودة، بأسلوب «زجاج».
///
/// العرض بس اللي اتغيّر: مفتاح فيديو/صوت فوق، كل خيار في صف بيقول هو إيه وحجمه
/// المتوقع، والخيار المختار معلّم بوضوح، وزرار تأكيد واحد تحت.
/// القيم اللي بتتبعت للمحرك (`formatId` والأرقام) زي ما هي بالظبط.
Future<void> showFormatSheet({
  required BuildContext context,
  required MediaInfo media,
  required String folder,
  required SaveFolders folders,
  required void Function(
    FormatOption option,
    List<DownloadOption> extras,
    SubtitleTrack? subtitle, {
    bool embedSubtitle,
    bool hardSubtitle,
    bool transcript,
  })
  onStart,
  bool preferAudio = false,

  /// تاب «نص فقط»: الإعدادات المحفوظة، وحفظها، والتنفيذ.
  TextOnlySettings textSettings = const TextOnlySettings(),
  ValueChanged<TextOnlySettings>? onTextSettings,
  Future<void> Function(TextOnlySettings settings)? onStartTextOnly,
  Future<void> Function()? onPickTextFolder,
  Future<void> Function()? onResetTextFolder,

  /// صف «جودات أخرى»: بيظهر بس لما المتصل يبعته (مسار سريع زي فيسبوك)،
  /// وبيشغّل فحص المحرك **بالطلب** بدل ما يتشغّل لوحده في الخلفية.
  Future<void> Function()? onMoreQualities,

  /// تجهيز نسخة للمشاهدة جوّه التطبيق. بيتبعت الـoption وبيرجع مسار الملف.
  Future<String> Function(
    FormatOption option,
    void Function(double percent) onProgress,
  )?
  onPrepareWatch,
  ValueListenable<MediaInfo?>? mediaNotifier,

  /// الاستخراج لسه شغّال: بنعرض هيكل متحرك بدل ما الشيت يبقى فاضي.
  bool loading = false,

  /// رابط الفيديو: خدمة الترجمة بتاخده عشان تجيب اللغات والملف.
  String? videoUrl,

  /// خدمة الترجمة: بتتبدّل في الاختبارات.
  TranscriptApi? transcriptApi,
  String? visitorData,

  /// صف من InnerTube: بيتشغّل على طول من رابطه، ومفيش له تنزيل.
  Future<void> Function(String url, String label)? onPlayDirect,

  /// إثبات إن الرابط بيتحرك فعلًا قبل ما نفتح المشغّل. null معناها
  /// «ماتسألش» (اختبارات، أو مصدر مش يوتيوب).
  Future<bool> Function(String url)? provePlayable,

  /// بعد التجهيز (تنزيل + دمج): بنشغّل الملف اللي اتجهّز.
  Future<void> Function(String path, String label)? onPlayPrepared,
}) {
  // خدمة النص بقت للاحتياطي وقت التنزيل بس (app.dart _finishSubtitle)، مش
  // لمصدر اللغات: القايمة من المحرك. البارامتر سايبه عشان الاختبارات
  // القديمة ماتتكسرش.
  // القوايم بتتحسب جوّه الباني كل مرة، عشان تحديث الجودات اللي بيوصل من
  // المحرك يغيّر اللي معروض على طول والشيت مفتوح.
  List<FormatOption> audio = const <FormatOption>[];
  List<FormatOption> video = const <FormatOption>[];
  FormatOption? selected;
  FormatKind tab = FormatKind.video;
  // تاب «نص فقط»: مفيش ميديا خالص، ومفيش فحص.
  bool textOnly = false;
  // المدخل: تلات كروت متراكبة. لحد ما المستخدم يختار، الشيت بيعرض الكروت
  // بس، وبعد الاختيار بيعرض خيارات الوضع المختار.
  bool modePicked = false;
  TextOnlySettings textState = textSettings;
  String originalCode = '';
  bool seeded = false;
  StateSetter? refresh;

  // خيارات إضافية بتتبني في دوال نقية في download_options.dart.
  bool trimOpen = false;
  // الترجمة: مفتاح في الشيت، مقفول افتراضيًا. القايمة بتتبني من اللي الفيديو
  // عنده فعلًا، وبتوصل مع الفحص نفسه أو مع حدث التحديث بعده.
  bool subtitleOn = false;
  SubtitleTrack? subtitleChoice;

  /// المفتاحين اللي المستخدم طلبهم بنفسه: الترجمة تبان في الفيديو اللي في
  /// المعرض، والنص يتكتب في ملف. الاتنين مستقلين عن بعض.
  bool subtitleBurn = true;
  bool subtitleTranscript = true;


  // لسه بندوّر على ترجمة؟ البلوك المموّه ظاهر في نص الشاشة لحد ما الإجابة
  // توصل، وبعدها بيقفل لوحده.
  bool checkingSubtitles = false;
  // الشيت فتح وهو مستني الجودات، والانتظار طال: بنقول للمستخدم بدل ما
  // يفضل قاعد قصاد هياكل فاضية للأبد.
  bool formatTimedOut = false;
  Timer? formatTimer;
  // المستخدم لغى الانتظار: مانقولش «مفيش ترجمة» ولا «فشلت»، بنسكت.
  bool subtitleCancelled = false;
  OverlayEntry? checkEntry;
  // سبب فشل التحقق من الترجمات، لو حصل.
  String? subtitleProblem;
  // استنينا الترجمات ووصلت متأخرة: بنقول للمستخدم بدل ما نفضل بندور.
  bool captionsTimedOut = false;
  Timer? captionsTimer;
  // مفتاح الترجمة: لما يتفتح بنزوّد الشيت لمكانه، فاللغات تبان تحته على طول
  // بدل ما يفضل المستخدم يدوّر عليها بسكرول.
  final switchKey = GlobalKey();
  // القايمة أطول من الشيت، والسكرول بيسيب صف مقصوص على الحد. عشان مايبقاش
  // شكل قايمة مكسورة، بنخفّف الحد بحجاب ناعم أول ما يبقى فيه حاجة مستخبية.
  final scrollController = ScrollController();
  bool fadeTop = false;
  bool fadeBottom = false;
  bool scrollHooked = false;
  // فيديوهات يوتيوب بترجّع أحيانًا ١٦٠ لغة تلقائية. بنعرض أول ١٢ بس
  // وورا زرار «كل اللغات»، عشان الشيت مايبقاش لستة مالهاش آخر.
  bool subtitleAll = false;
  const int subtitleShown = 12;
  // جودات الفيديو: الأعلى بس في الأول، والباقي ورا «جودات أقل». السبب إن
  // قايمة طويلة بتخلي الخيار المختار (اللي الزرار بيقول عليه) برّه الشاشة،
  // فيبان كأن الصفوف بتقول حاجة والزرار بيقول حاجة تانية.
  bool videoAll = false;
  // «جودات أخرى»: الفحص بيتشغّل بالطلب، والحالة بتقول إنه شغّال بدل ما
  // الزرار يبان ميت.
  bool moreQualitiesBusy = false;
  bool moreQualitiesAsked = false;
  // الصف اللي بيتجهّز دلوقتي ونسبة تقدّمه: الشيت بيوري الشغل بدل ما يقفل
  // ساكت لما مفيش ستريم جاهز.
  String? preparingId;
  double preparingPercent = 0;
  const int videoShown = 4;
  final fromController = TextEditingController();
  final toController = TextEditingController();
  // مفاتيح الخانتين: بنسكرول لواحدة منهم لما تتاخد.
  final fromKey = GlobalKey();
  final toKey = GlobalKey();
  // مدى النص: خانتين مستقلين عن خانتين القص، عشان كارت النص مالوش علاقة
  // بالقص على المحرك: المدى هنا بيقصّ الكيوات نفسها في الملف.
  final textFromController = TextEditingController();
  final textToController = TextEditingController();
  final textFromKey = GlobalKey();
  final textToKey = GlobalKey();
  bool textTrimOpen = false;

  /// بلوك البحث عن ترجمة: مموّه في نص الشاشة فوق الشيت، وبيتقفل لوحده.
  /// الانتظار بقى سطر جوّه الشيت، مش ستارة على الشاشة: صفوف الجودة لازم
  /// تفضل قابلة للدوس وهو بيدوّر على ترجمة.
  void _showCheck(BuildContext host) {
    // مفيش Overlay خالص. الحالة بتعرض نفسها من `checkingSubtitles`.
  }

  void _hideCheck() {
    final entry = checkEntry;
    checkEntry = null;
    entry?.remove();
  }

  /// «إلغاء» في سطر البحث عن ترجمة: نسيب الانتظار من غير ما نقول إن الفيديو
  /// مفيهوش ترجمة، لأننا ماعرفناش.
  void _cancelSubtitleCheck() {
    _hideCheck();
    captionsTimer?.cancel();
    captionsTimer = null;
    refresh?.call(() {
      checkingSubtitles = false;
      captionsTimedOut = false;
      subtitleProblem = null;
      subtitleCancelled = true;
    });
  }

  /// بيسكرول لخانة الوقت اللي اتاخدت، فتبان فوق الكيبورد وهي بتتكتب.
  void _revealField(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        alignment: 0.2,
      );
    });
  }

  /// بنزوّد الشيت لمكان المفتاح، فاللغات تبان تحته على طول.
  void _scrollToSwitch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = switchKey.currentContext;
      if (anchor == null) return;
      Scrollable.ensureVisible(
        anchor,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  /// فتح/قفل الترجمة.
  ///
  /// أول طريقة: خدمة النص (بتدي قايمة اللغات وملف vtt). لو فشلت أو عدّت
  /// الـ٨ ثواني، المحرك هو الاحتياطي: قايمة الترجمات اللي جت مع الاستخراج،
  /// أو الحدث اللي بيوصل بعده. و«مفيش ترجمة» بتتقال بس لما حد منهم يقولها
  /// وهو رد فعلًا — مش لما إحنا مش عارفين.
  Future<void> _setSubtitles(bool value, BuildContext sheetContext) async {
    final live = mediaNotifier?.value ?? media;
    captionsTimer?.cancel();
    captionsTimer = null;
    if (!value) {
      _hideCheck();
      refresh?.call(() {
        subtitleOn = false;
        checkingSubtitles = false;
        captionsTimedOut = false;
        subtitleChoice = null;
        subtitleProblem = null;
      });
      return;
    }
    // اللغات معروفة أصلًا (من المسار السريع أو من المحرك)؟ بتظهر على طول.
    // مفيش «بندوّر على ترجمة» وهي قدامنا: الانتظار محسوس ومش حقيقي.
    final known = usableSubtitleTracks(live.subtitles);
    if (known.isNotEmpty) {
      refresh?.call(() {
        subtitleOn = true;
        checkingSubtitles = false;
        captionsTimedOut = false;
        subtitleProblem = null;
        // اختيار المستخدم مابيتغيّرش لو كان اختار قبل كده.
        subtitleChoice ??= known.first;
      });
      _scrollToSwitch();
      return;
    }
    refresh?.call(() {
      subtitleOn = true;
      checkingSubtitles = true;
      subtitleCancelled = false;
      captionsTimedOut = false;
      subtitleProblem = null;
      subtitleChoice = null;
    });
    _showCheck(sheetContext);
    _scrollToSwitch();

    // القايمة من المحرك بس.
    //
    // خدمة النص مش بتضيف صفوف هنا: اللغة اللي بتتعرض للمستخدم لازم المحرك
    // يقدر ينزّلها فعلًا، والخدمة بتعرف فيديوهات المحرك مش عارف ينزّلها.
    // اللي المحرك رجّعه فاضي وعنده إجابة نهائية معناه «مفيش ترجمة»، واللي
    // لسه بيدوّر بنستنى حدثه أو المهلة.
    if (live.captionsChecked) {
      // المحرك قال إن الفيديو مالوش ترجمة (رد فعلًا، مش تخمين).
      _hideCheck();
      refresh?.call(() {
        checkingSubtitles = false;
        subtitleProblem = null;
      });
      return;
    }
    captionsTimer = Timer(const Duration(seconds: 25), () {
      _hideCheck();
      refresh?.call(() {
        checkingSubtitles = false;
        captionsTimedOut = true;
      });
    });
  }

  void onMediaChanged() {
    final live = mediaNotifier?.value;
    // الجودات وصلت: مفيش انتظار يتسقّف.
    if (live != null && live.formats.isNotEmpty && formatTimer != null) {
      formatTimer?.cancel();
      formatTimer = null;
      if (formatTimedOut) refresh?.call(() => formatTimedOut = false);
    }
    if (checkingSubtitles && live != null) {
      final known = usableSubtitleTracks(live.subtitles);
      if (known.isNotEmpty || live.captionsChecked) {
        captionsTimer?.cancel();
        captionsTimer = null;
        _hideCheck();
        refresh?.call(() {
          checkingSubtitles = false;
          if (known.isNotEmpty) {
            if (subtitleChoice == null) subtitleChoice = known.first;
          }
        });
        return;
      }
    }
    refresh?.call(() {});
  }

  /// بيحدّث حجاب الحدود: فوق لو فيه حاجة فوق، وتحت لو فيه حاجة تحت.
  void _syncFades() {
    if (!scrollController.hasClients) return;
    final position = scrollController.position;
    final top = position.pixels > 2;
    final bottom = position.pixels < position.maxScrollExtent - 2;
    if (top == fadeTop && bottom == fadeBottom) return;
    refresh?.call(() {
      fadeTop = top;
      fadeBottom = bottom;
    });
  }

  /// حجاب ناعم على حدود القايمة: الصف اللي على الحرف بيتلاشى بدل ما يبان
  /// مقصوص نصّه.
  Widget _fadedScroll(Widget child) {
    // دايمًا بنلفّ القايمة بنفس الشكل، حتى لو مفيش حجاب دلوقتي: تغيير شكل
    // الشجرة بيخلق SingleChildScrollView جديد، والسكرول بيرجع لأول القايمة.
    return ShaderMask(
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Colors.white.withValues(alpha: fadeTop ? 0.0 : 1.0),
          Colors.white,
          Colors.white,
          Colors.white.withValues(alpha: fadeBottom ? 0.0 : 1.0),
          Colors.white.withValues(alpha: fadeBottom ? 0.0 : 1.0),
        ],
        stops: const <double>[0.0, 0.08, 0.80, 0.88, 1.0],
      ).createShader(rect),
      blendMode: BlendMode.dstIn,
      child: child,
    );
  }

  // الترجمات اللي بتيجي من المحرك بعد ما الشيت فتح بتوصل من النوتيفاير ده،
  // ومن غيره البلوك بيفضل لحد المهلة حتى لو الإجابة وصلت.
  mediaNotifier?.addListener(onMediaChanged);

  // سقف انتظار الجودات: الفحص نفسه ليه مهلة، والشيت ليه مهلة أطول شوية.
  // من غير السقف ده، فحص فشل بيسيب الشيت هياكل فاضية ومفيش زرار تنزيل
  // ومفيش سبب مكتوب.
  if (loading) {
    formatTimer = Timer(const Duration(seconds: 45), () {
      refresh?.call(() {
        if ((mediaNotifier?.value ?? media).formats.isEmpty)
          formatTimedOut = true;
      });
    });
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    // فتح وقفل أسرع من الافتراضي، عشان الإحساس يبقى فوري.
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 200),
      reverseDuration: Duration(milliseconds: 150),
    ),
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          refresh = setSheetState;
          if (!scrollHooked) {
            scrollHooked = true;
            scrollController.addListener(_syncFades);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (scrollController.hasClients) _syncFades();
            });
          }
          final live = mediaNotifier?.value ?? media;
          audio = live.formats
              .where((f) => f.kind == FormatKind.audio)
              .toList();
          // تاب الفيديو: أربع جودات معروفة بالكتير، جودة واحدة لكل ارتفاع.
          // قبل كده كان بياخد كل صف رجع (عشرين صف، نفس الجودة WEBM وMP4).
          // الجودات اللي هتتعرض: أربع معروفة، وبس اللي ينفع يتنزّل فعلًا
          // (فيديو + صوت يندمجوا). اللي مش هيتسلّم مايظهرش.
          video = deliverableVideoRows(live.formats);
          if (!seeded) {
            // مفيش اختيار قبل ما الجودات توصل.
            //
            // الشيت بيفتح على العنوان والفحص لسه شغّال، وساعتها القايمتين
            // فاضيين. القفل بدري كان بيقع على الصوت — البديل الوحيد لما
            // الفيديو فاضي — وأول ما صفوف الفيديو توصل الشيت بيفضل على تاب
            // الصوت، فيبقى الفيديو اللي المستخدم فتحه بيتنزّل صوت.
            // بنستنى أول صف حقيقي، وبعدها بنختار.
            if (video.isNotEmpty || audio.isNotEmpty) {
              seeded = true;
              tab = preferAudio && audio.isNotEmpty
                  ? FormatKind.audio
                  : (video.isNotEmpty ? FormatKind.video : FormatKind.audio);
              selected = preferAudio && audio.isNotEmpty
                  ? audio.first
                  : (video.isNotEmpty
                        ? video.first
                        : (audio.isNotEmpty ? audio.first : null));
            }
          } else if (selected == null) {
            // الشيت ممكن يفتح على الهوية قبل الجودات: أول ما توصل، بنختار
            // أول خيار في التاب المفتوح، عشان الزرار مايفضلش ميت.
            selected = tab == FormatKind.audio
                ? (audio.isNotEmpty
                      ? audio.first
                      : (video.isNotEmpty ? video.first : null))
                : (video.isNotEmpty
                      ? video.first
                      : (audio.isNotEmpty ? audio.first : null));
          } else if (!live.formats.any(
            (f) => f.formatId == selected!.formatId && f.kind == selected!.kind,
          )) {
            // القايمة اتغيّرت: الاختيار القديم مش موجود، فبنختار أول واحد.
            selected = video.isNotEmpty
                ? video.first
                : (audio.isNotEmpty ? audio.first : null);
          }
          final limitedNow = live.limited;
          final trimError = trimProblem(
            fromController.text,
            toController.text,
            durationSeconds: media.durationSeconds,
          );
          final fromSeconds = parseMmSs(fromController.text);
          final toSeconds = parseMmSs(toController.text);
          final trimSummary =
              fromController.text.trim().isEmpty &&
                  toController.text.trim().isEmpty
              ? 'الفيديو كله'
              : (trimError == null && fromSeconds != null && toSeconds != null
                    ? '${fromController.text.trim()} إلى ${toController.text.trim()}'
                    : 'ناقص');
          // مدى النص: نفس قواعد القص، بس بيتطبّق على الكيوات.
          final textTrimError = trimProblem(
            textFromController.text,
            textToController.text,
            durationSeconds: media.durationSeconds,
          );
          final textFromSeconds = parseMmSs(textFromController.text);
          final textToSeconds = parseMmSs(textToController.text);
          final textTrimSummary =
              textFromController.text.trim().isEmpty &&
                  textToController.text.trim().isEmpty
              ? 'النص كله'
              : (textTrimError == null &&
                        textFromSeconds != null &&
                        textToSeconds != null
                    ? '${textFromController.text.trim()} إلى ${textToController.text.trim()}'
                    : 'ناقص');
          final textRangeOk = textTrimError == null &&
              textFromSeconds != null &&
              textToSeconds != null;
          textState = textState.copyWith(
            rangeStart: textRangeOk ? textFromSeconds : null,
            rangeEnd: textRangeOk ? textToSeconds : null,
          );
          final audioMode = !textOnly && tab == FormatKind.audio;
          final shown = tab == FormatKind.audio ? audio : video;
          // المختار لازم يبقى ظاهر دايمًا، حتى لو برّه أول كام صف.
          final head = videoAll ? shown : shown.take(videoShown).toList();
          final visible = <FormatOption>[
            ...head,
            if (selected != null &&
                !head.any((option) => option.id == selected!.id))
              selected!,
          ];
          final moreCount = shown.length - head.length;
          final pending = loading && live.formats.isEmpty && !formatTimedOut;
          // اللغات المعروضة: اللي خدمة الترجمة رجّعتها الأول، وإلا اللي
          // المحرك رجّعها.
          final engineTracks = usableSubtitleTracks(live.subtitles);
          // المحرك هو مصدر القايمة: كل صف بيتعرض لازم يكون قابل للتنزيل.
          final tracks = withTranslations(engineTracks);
          final hasMoreTracks = _hasMoreTracks(tracks);
          // نص فقط: نفس الحاوية، ومحتواها لوحة النص. مفيش فحص ومفيش ميديا.
          final textUsable = tracks
              .where((track) => track.translateTo == null)
              .toList();
          if (originalCode.isEmpty && textUsable.isNotEmpty) {
            originalCode = textUsable.first.code;
          }
          Widget textScroll() => _fadedScroll(
            SingleChildScrollView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(
                16,
                2,
                16,
                24 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // مدى زمني للنص: بيقصّ الكيوات على الجزء المطلوب،
                  // والملف الناتج بيبدأ من صفر.
                  _ExpandRow(
                    open: textTrimOpen,
                    title: 'جزء محدد من النص',
                    value: textTrimSummary,
                    onTap: () =>
                        setSheetState(() => textTrimOpen = !textTrimOpen),
                  ),
                  if (textTrimOpen) ...[
                    Row(
                      children: [
                        Expanded(
                          child: _TimeField(
                            label: 'من',
                            controller: textFromController,
                            fieldKey: textFromKey,
                            onFocus: () => _revealField(textFromKey),
                            onChanged: (_) => setSheetState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _TimeField(
                            label: 'إلى',
                            controller: textToController,
                            fieldKey: textToKey,
                            onFocus: () => _revealField(textToKey),
                            onChanged: (_) => setSheetState(() {}),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 10),
                      child: Text(
                        textTrimError ??
                            'سيبهم فاضيين لو عايز النص كله. الملف الناتج بيبدأ من صفر.',
                        style: SafiText.meta.copyWith(
                          color: textTrimError == null
                              ? SafiColors.muted
                              : const Color(0xFFFCA5A5),
                        ),
                      ),
                    ),
                  ],
                  TextOnlyPanel(
                settings: textState,
                tracks: tracks,
                originalCode: originalCode,
                busy: false,
                onChanged: (next) {
                  setSheetState(() => textState = next);
                  onTextSettings?.call(next);
                },
                onOriginalCode: (code) =>
                    setSheetState(() => originalCode = code),
                onPickFolder: () async {
                  await onPickTextFolder?.call();
                  setSheetState(() {});
                },
                  onResetFolder: () async {
                    await onResetTextFolder?.call();
                    setSheetState(() {});
                  },
                  ),
                ],
              ),
            ),
          );

          return Container(
            // الشيت مثبّت في آخر الشاشة، فلازم يتزق لفوق بمقدار الكيبورد
            // بنفسه: الشيت مش بيتزق لوحده، فالحقل اللي تحت يفضل مستخبي
            // ورا الكيبورد وهو بيتكتب.
            margin: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF17140E), Color(0xFF0B0C0E)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              border: Border.all(color: SafiColors.edge),
            ),
            child: SafeArea(
              top: false,
              // ارتفاع الشيت بيخصم لوحة المفاتيح: قبل كده كان بياخد ٩٤٪ من
              // الشاشة الكاملة، فالخانة اللي تحت تفضل تحت الكيبورد ومش
              // بتتشاف وهي بتتكتب (عيب حقل وقت القص).
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.94 -
                      MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 8),
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 56,
                            height: 36,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: const RadialGradient(
                                center: Alignment(-0.6, -0.6),
                                radius: 1.3,
                                colors: [Color(0xFF2B3A5C), Color(0xFF101521)],
                              ),
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              size: 20,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  decodeHtmlEntities(media.title),
                                  // عنوان لاتيني في واجهة عربية: من غير
                                  // الاتجاه الصح النقط بتبان في أول السطر.
                                  textDirection: directionForTitle(decodeHtmlEntities(media.title)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SafiText.cardTitle,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [
                                        formatDuration(media.durationSeconds),
                                        // الاسم الداخلي (facebook_fast)
                                        // مايبانش للمستخدم: بنعرض اسم عربي.
                                        sourceLabel(media.source),
                                      ]
                                      .where((part) => part.isNotEmpty)
                                      .join(' · '),
                                  style: SafiText.meta,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: SafiColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...[
                      // المدخل: تلات كروت متراكبة (فيديو / صوت / نص فقط).
                      if (!modePicked)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: ModeCards(
                            // مش معطّلة والجودات لسه بتوصل: اختيار الوضع
                            // قبل الجودات مفيد، والصفوف بتظهر لما تجهز.
                            busy: false,
                            onPick: (mode) => setSheetState(() {
                              modePicked = true;
                              textOnly = mode == DownloadMode.text;
                              if (textOnly && modePicked) return;
                              tab = mode == DownloadMode.audio
                                  ? FormatKind.audio
                                  : FormatKind.video;
                              final list = tab == FormatKind.audio
                                  ? audio
                                  : video;
                              if (list.isNotEmpty &&
                                  (selected == null || selected!.kind != tab)) {
                                selected = list.first;
                              }
                            }),
                          ),
                        ),
                      // بعد الاختيار: سطر واحد بيقول الوضع الحالي ويرجّع للكروت.
                      if (modePicked)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: Row(
                            children: [
                              Container(
                                key: const ValueKey<String>('mode-chip'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: SafiColors.gold.withValues(alpha: 0.14),
                                  borderRadius:
                                      BorderRadius.circular(SafiRadius.chip),
                                ),
                                child: Text(
                                  textOnly
                                      ? DownloadMode.text.title
                                      : (tab == FormatKind.audio
                                            ? DownloadMode.audio.title
                                            : DownloadMode.video.title),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: SafiColors.gold,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                key: const ValueKey<String>('mode-change'),
                                onPressed: () =>
                                    setSheetState(() => modePicked = false),
                                child: const Text(
                                  'تغيير',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: SafiColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      // قبل اختيار النوع مفيش خيارات خالص: الكروت بس.
                      // اختيار نوع معناه إن خياراته بقت هي المعروضة،
                      // وساعتها بيظهر زرار التنزيل كمان.
                      if (modePicked && textOnly)
                        Flexible(child: textScroll())
                      else if (modePicked)
                      Flexible(
                        child: _fadedScroll(
                          SingleChildScrollView(
                            controller: scrollController,
                            // مساحة تحت كفاية إن آخر صف (خيارات جنب/جوّه الفيديو)
                            // يبان كامل فوق شريط التنزيل الثابت.
                            // + ارتفاع الكيبورد: آخر صف لازم يتسكرول فوقه،
                            // مش يفضل تحته.
                            padding: EdgeInsets.fromLTRB(
                              16,
                              2,
                              16,
                              74 + MediaQuery.viewInsetsOf(context).bottom,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // لسه بنجهّز: هيكل متحرك مكان صفوف الجودة، بنفس
                                // مقاساتها عشان مفيش قفزة لما البيانات توصل.
                                if (pending) const SheetSkeleton(),
                                for (final option in visible)
                                  _OptionRow(
                                    option: option,
                                    selected: option.id == selected?.id,
                                    onTap: () => setSheetState(() {
                                      selected = option;
                                    }),
                                    preparing: preparingId == option.id
                                        ? preparingPercent
                                        : null,
                                    // الزرار بيظهر لما فيه حاجة تتشغّل:
                                    // ستريم جاهز، أو نسخة نقدر نجهّزها.
                                    // صف مالوش الاتنين مايتعرضش عليه زرار.
                                    // مفيش زرار تشغيل في الصف: الصف اختيار بس،
                                    // والتشغيل من الزرار الواحد اللي فوق الشيت.
                                  ),
                                if (shown.length > videoShown)
                                  _ExpandRow(
                                    open: videoAll,
                                    title: 'جودات أقل',
                                    value: videoAll ? 'أقل' : '$moreCount جودة',
                                    onTap: () => setSheetState(
                                      () => videoAll = !videoAll,
                                    ),
                                  ),
                                if (!pending && shown.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 18,
                                    ),
                                    child: Text(
                                      // انتظرنا وملقيناش جودات: دي حالة نهائية
                                      // بنقولها، مش هياكل فاضية للأبد.
                                      formatTimedOut && live.formats.isEmpty
                                          ? tooSlowMessage
                                          : (tab == FormatKind.audio
                                                ? 'مفيش صوت منفصل للرابط ده، جرّب تبويب الفيديو.'
                                                : 'مفيش فيديو للرابط ده، جرّب تبويب الصوت.'),
                                      textAlign: TextAlign.center,
                                      style: SafiText.meta,
                                    ),
                                  ),
                                const SizedBox(height: 10),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: 3,
                                    right: 2,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.folder_outlined,
                                        size: 12,
                                        color: SafiColors.muted.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          'الفيديو: ${shortenFolder(folders.video)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: SafiText.meta.copyWith(
                                            fontSize: 10.5,
                                            color: SafiColors.muted.withValues(
                                              alpha: 0.75,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: 8,
                                    right: 2,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.folder_outlined,
                                        size: 12,
                                        color: SafiColors.muted.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          'الصوت: ${shortenFolder(folders.audio)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: SafiText.meta.copyWith(
                                            fontSize: 10.5,
                                            color: SafiColors.muted.withValues(
                                              alpha: 0.75,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (limitedNow) ...[
                                  Text(
                                    'يوتيوب بيدّي جودات محدودة للفيديو ده دلوقتي. التنزيل شغال عادي، بس القايمة أقصر من المعتاد.',
                                    style: SafiText.meta.copyWith(
                                      color: const Color(0xFFE7C87A),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                ],
                                // مسار سريع (فيسبوك/تيك توك): الجودات اللي
                                // معانا من الصفحة. لو المستخدم عايز أكتر،
                                // الفحص بيتشغّل بدوسة صريحة — مش لوحده في
                                // الخلفية على كل فيديو.
                                if (onMoreQualities != null && !moreQualitiesAsked)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2, bottom: 6),
                                    child: _SubtitleChoice(
                                      label: moreQualitiesBusy
                                          ? 'بندوّر على جودات تانية…'
                                          : 'جودات أخرى (من يوتيوب)',
                                      selected: false,
                                      expand: true,
                                      onTap: moreQualitiesBusy
                                          ? () {}
                                          : () async {
                                              setSheetState(
                                                () => moreQualitiesBusy = true,
                                              );
                                              await onMoreQualities();
                                              setSheetState(() {
                                                moreQualitiesBusy = false;
                                                moreQualitiesAsked = true;
                                              });
                                            },
                                    ),
                                  ),
                                // الترجمة و«جزء محدد» مستقلين عن الجودات: بيبانوا
                                // حتى والجودات لسه بتوصل.
                                const _Hairline(),
                                _SubtitleSwitchRow(
                                  key: switchKey,
                                  on: subtitleOn,
                                  onChanged: (value) =>
                                      _setSubtitles(value, context),
                                ),
                                // بندوّر: سطر واحد جوّه الشيت، وفيه «إلغاء»،
                                // وصفوف الجودة فوقه بتفضل شغالة.
                                if (subtitleOn && checkingSubtitles)
                                  _SubtitleCheckingRow(
                                    onCancel: _cancelSubtitleCheck,
                                  ),
                                if (subtitleOn && !checkingSubtitles)
                                  if (tracks.isEmpty)
                                    if (subtitleCancelled)
                                      const SizedBox.shrink()
                                    else
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          2,
                                          2,
                                          2,
                                          10,
                                        ),
                                        child: Text(
                                          // المحرك قال إن مفيش ترجمة؟ دي إجابة،
                                          // مش فشل. الفشل بيتقال بس لما مفيش إجابة.
                                          subtitleNoneText(
                                            source: live.source,
                                            captionsChecked:
                                                live.captionsChecked,
                                            timedOut: captionsTimedOut,
                                            problem: subtitleProblem != null,
                                          ),
                                          style: SafiText.meta.copyWith(
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      )
                                  else ...[
                                    for (final track in _visibleTracks(
                                      tracks,
                                      all: subtitleAll,
                                      limit: subtitleShown,
                                      chosen: subtitleChoice,
                                    ))
                                      _SubtitleChoice(
                                        // المترجمة: الاسم فوق واللغة الأصلية
                                        // تحته بسطر صغير. العادية زي ما كانت:
                                        // سطر واحد فيه «· تلقائي» لو تلقائية.
                                        label: track.translateTo != null
                                            ? track.title
                                            : track.label,
                                        sub: track.translateTo != null
                                            ? track.note
                                            : null,
                                        selected:
                                            subtitleChoice?.id == track.id,
                                        onTap: () {
                                          setSheetState(
                                            () => subtitleChoice = track,
                                          );
                                        },
                                      ),
                                    // القايمة المصغّرة عربي + إنجليزي،
                                    // والباقي ورا زرار واحد.
                                    if (!subtitleAll && hasMoreTracks)
                                      _SubtitleChoice(
                                        label: 'إظهار باقي الترجمات',
                                        selected: false,
                                        expand: true,
                                        onTap: () => setSheetState(
                                          () => subtitleAll = true,
                                        ),
                                      ),
                                    if (subtitleAll && hasMoreTracks)
                                      _SubtitleChoice(
                                        label: 'إخفاء باقي الترجمات',
                                        selected: false,
                                        expand: true,
                                        onTap: () => setSheetState(
                                          () => subtitleAll = false,
                                        ),
                                      ),
                                    const SizedBox(height: 6),
                                    // مفتاحين: واحد للفيديو اللي في المعرض،
                                    // وواحد لملف النص. مفيش نص ثابت بيتكلم
                                    // عن الاتنين مع بعض.
                                    // مفتاح «الإظهار في المعرض» للفيديو بس:
                                    // الصوت مالوش صورة تظهر فيها الترجمة.
                                    if (subtitleChoice != null &&
                                        !audioMode) ...[
                                      _SubtitleToggleBlock(
                                        blockKey: const ValueKey<String>(
                                          'subtitle-burn-block',
                                        ),
                                        title: 'إظهار الترجمة في المعرض',
                                        caption: subtitleBurn
                                            ? 'الترجمة تبقى جزء من الفيديو نفسه، وبياخد وقت أطول شوية.'
                                            : 'الفيديو ينزل زي ما هو، والترجمة ملف جنبه.',
                                        on: subtitleBurn,
                                        onChanged: (value) => setSheetState(
                                          () => subtitleBurn = value,
                                        ),
                                      ),
                                      if (subtitleBurn && _longVideo(media))
                                        const Padding(
                                          padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
                                          child: Text(
                                            'فيديو ٤٥ دقيقة أو أكتر: الفيديو هيتعمل من أول وجديد، فالوقت أطول من التنزيل نفسه.',
                                            style: TextStyle(
                                              fontSize: 11,
                                              height: 1.45,
                                              color: SafiColors.gold,
                                            ),
                                          ),
                                        ),
                                    ],
                                    // ملف النص بيتعمل من التركة على أي وضع،
                                    // فالمفتاح ده بيفضل على الصوت كمان.
                                    if (subtitleChoice != null) ...[
                                      _SubtitleToggleBlock(
                                        blockKey: const ValueKey<String>(
                                          'subtitle-transcript-block',
                                        ),
                                        title: 'ملف النص والترجمة',
                                        caption: subtitleTranscript
                                            ? 'ملف نص منظّم في Documents/Safi/الترجمات، من غير طوابع وقت.'
                                            : 'مفيش ملف نص، والترجمة تفضل ملف .srt جنب الفيديو.',
                                        on: subtitleTranscript,
                                        onChanged: (value) => setSheetState(
                                          () => subtitleTranscript = value,
                                        ),
                                      ),
                                    ],
                                  ],
                                _ExpandRow(
                                  open: trimOpen,
                                  title: audioMode
                                      ? 'جزء محدد من الصوت'
                                      : 'جزء محدد من الفيديو',
                                  value: trimSummary,
                                  onTap: () =>
                                      setSheetState(() => trimOpen = !trimOpen),
                                ),
                                if (trimOpen) ...[
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _TimeField(
                                          label: 'من',
                                          controller: fromController,
                                          fieldKey: fromKey,
                                          onFocus: () => _revealField(fromKey),
                                          onChanged: (_) =>
                                              setSheetState(() {}),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _TimeField(
                                          label: 'إلى',
                                          controller: toController,
                                          fieldKey: toKey,
                                          onFocus: () => _revealField(toKey),
                                          onChanged: (_) =>
                                              setSheetState(() {}),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      trimError ??
                                          _trimHint(fromSeconds, toSeconds),
                                      style: SafiText.meta.copyWith(
                                        color: trimError == null
                                            ? SafiColors.muted
                                            : const Color(0xFFFCA5A5),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    // الشيت شيت تنزيل: كل صف ظاهر ليه زرار تنزيل حقيقي.
                    // صفوف رد InnerTube بتتنزّل مسارين وتتدمج، واللي مش هيتسلّم
                    // مايتعرضش أصلًا (deliverableVideoRows).
                    if (textOnly && modePicked)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        child: SizedBox(
                          height: 48,
                          child: FilledButton(
                            key: const ValueKey<String>('text-only-start'),
                            onPressed: textUsable.isEmpty ||
                                    onStartTextOnly == null
                                ? null
                                : () {
                                    Navigator.of(context).pop();
                                    unawaited(
                                      onStartTextOnly(textState.copyWith()),
                                    );
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: SafiColors.gold,
                              foregroundColor: const Color(0xFF1A1206),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: const TextStyle(
                                fontFamily: 'Noto Sans Arabic',
                                fontFamilyFallback: kFontFallback,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            child: const Text('تحميل النص فقط'),
                          ),
                        ),
                      ),
                    if (!pending && !textOnly && modePicked)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        child: _ConfirmButton(
                          option: selected,
                          onTap: selected == null || trimError != null
                              ? null
                              : () {
                                  final option = selected!;
                                  final extras = <DownloadOption>[
                                    if (fromSeconds != null &&
                                        toSeconds != null &&
                                        trimError == null)
                                      ...trimOptions(fromSeconds, toSeconds),
                                  ];
                                  Navigator.of(context).pop();
                                  onStart(
                                    option,
                                    extras,
                                    subtitleChoice,
                                    // الاختيار مش معروض دلوقتي، فالقيمة false
                                    // دايمًا. الكود اللي بيقراها زي ما هو.
                                    embedSubtitle: false,
                                    // المفتاحين بقوا بيد المستخدم: الفيديو
                                    // في المعرض، وملف النص.
                                    hardSubtitle:
                                        subtitleChoice != null && subtitleBurn,
                                    transcript:
                                        subtitleChoice != null &&
                                        subtitleTranscript,
                                  );
                                },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  ).whenComplete(() {
    captionsTimer?.cancel();
    _hideCheck();
    scrollController.dispose();
    mediaNotifier?.removeListener(onMediaChanged);
    formatTimer?.cancel();
    formatTimer = null;
    fromController.dispose();
    textFromController.dispose();
    textToController.dispose();
    toController.dispose();
  });
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.selected,
    required this.onTap,
    this.preparing,
  });

  final FormatOption option;
  final bool selected;
  final VoidCallback onTap;

  /// نسبة التجهيز لو الصف ده بيتجهّز دلوقتي.
  final double? preparing;

  @override
  Widget build(BuildContext context) {
    // التفاصيل من غير اسم الجودة في أولها (الاسم مكتوب فوقها أصلًا).
    final detail = option.sub.startsWith(option.label)
        ? option.sub
              .substring(option.label.length)
              .replaceFirst(RegExp(r'^\s*·\s*'), '')
        : option.sub;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.fromLTRB(12, 16, 14, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: BorderDirectional(
            start: BorderSide(
              color: selected ? SafiColors.gold : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? SafiColors.gold : SafiColors.text,
                    ),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: SafiColors.muted.withValues(
                          alpha: selected ? 0.95 : 0.8,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              const Icon(Icons.check_rounded, size: 17, color: SafiColors.gold),
            ],
          ],
        ),
      ),
    );
  }
}

/// زرار التأكيد: بيقول الخيار والحجم قبل ما تنزّل.
/// زرار التأكيد: الخيار والحجم قبل ما تنزّل. أقوى عنصر في الشيت، لوحده.
class _ConfirmButton extends StatelessWidget {
  const _ConfirmButton({required this.option, required this.onTap});

  final FormatOption? option;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final label = option == null
        ? 'تنزيل'
        : 'تنزيل · ${option!.label}${option!.sizeBytes != null && option!.sizeBytes! > 0 ? ' · ${formatBytes(option!.sizeBytes!)}' : ''}';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled
              ? SafiColors.gold
              : SafiColors.gold.withValues(alpha: 0.26),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.file_download_outlined,
              size: 19,
              color: enabled
                  ? const Color(0xFF14100A)
                  : const Color(0x9914100A),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: enabled
                      ? const Color(0xFF14100A)
                      : const Color(0x9914100A),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// خط شعرة واحد بين الجودات وإعدادات الشيت.
class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Container(height: 1, color: Colors.white.withValues(alpha: 0.05)),
  );
}

/// سطر قابل للفتح (الترجمة، الجزء المحدد): عنوان هادي وقيمة على الشمال.
class _ExpandRow extends StatelessWidget {
  const _ExpandRow({
    required this.open,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final bool open;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: SafiColors.text.withValues(alpha: 0.92),
                ),
              ),
            ),
            Text(value, style: SafiText.meta.copyWith(fontSize: 11.5)),
            const SizedBox(width: 6),
            Icon(
              open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 17,
              color: SafiColors.muted.withValues(alpha: 0.8),
            ),
          ],
        ),
      ),
    );
  }
}

/// حقل وقت بصيغة mm:ss.
/// السطر اللي تحت خانتي «من» و«إلى»: مثال للصيغة، أو ملخص اللي فهمناه.
String _trimHint(int? from, int? to) {
  if (from == null || to == null || to <= from) {
    return 'اكتب زي 1:20 أو 80 (ثواني). سيبهم فاضيين للفيديو كله.';
  }
  return 'من ${formatTrimInput(from)} إلى ${formatTrimInput(to)}'
      ' · المدة ${formatTrimInput(to - from)}';
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.controller,
    required this.onChanged,
    this.onFocus,
    this.fieldKey,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// بيتنادى لما الخانة تتاخد تركيز: بنزوّد السكرول عليها فوق الكيبورد.
  final VoidCallback? onFocus;

  /// مفتاح الخانة نفسها، اللي السكرول بيتوجه له.
  final GlobalKey? fieldKey;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey ?? ValueKey<String>('time-field-$label'),
      controller: controller,
      onChanged: onChanged,
      onTap: onFocus,
      keyboardType: TextInputType.datetime,
      textDirection: TextDirection.ltr,
      style: const TextStyle(fontSize: 12.5, color: SafiColors.text),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        hintText: '1:20',
        labelStyle: const TextStyle(fontSize: 11, color: SafiColors.muted),
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF5A5F66)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 10,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SafiRadius.small),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SafiRadius.small),
          borderSide: const BorderSide(color: SafiColors.gold),
        ),
      ),
    );
  }
}

/// اختيار ترجمة واحدة في شيت الجودة: نفس شكل صفوف الخيارات.
/// بلوك الانتظار: المحرك بيسأل عن الترجمات، وبنقول للمستخدم إننا شغالين.
/// صف الترجمة في الشيت: سؤال، ومفتاح، ومقفول افتراضيًا.
/// سطر «بندوّر على ترجمة»: صغير، جوّه الشيت، وفيه علامة إلغاء في الركن.
///
/// قبل كده كان ستارة في نص الشاشة بتمنع الدوس على صفوف الجودة، والمستخدم
/// ماكانش يقدر يختار جودة وهو مستني.
class _SubtitleCheckingRow extends StatelessWidget {
  const _SubtitleCheckingRow({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
      child: Row(
        children: <Widget>[
          const WaitingRing(size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'بندوّر على ترجمة…',
              style: SafiText.meta.copyWith(fontSize: 11.5),
            ),
          ),
          // نفس علامة الإلغاء في حالات الانتظار التانية: X في الركن،
          // بمساحة دوس ٤٤×٤٤.
          BusyCancel(onCancel: onCancel, size: 15),
        ],
      ),
    );
  }
}

/// ملف جنب الفيديو، ولا جوّاه؟
///
/// «جنبه» بيحفظ ملف srt بنفس اسم الفيديو، والمشغّل بيلاقيه لوحده.
/// «جوّاه» بيدمج الترجمة في الفيديو بنسخ مباشر من غير إعادة ترميز.
// الصف مش معروض في الشيت دلوقتي (الدمج محتاج ffmpeg حقيقي). الكلاس بيفضل
// هنا عشان يرجع بنفس الشكل لما الدمج يبقى شغّال.
// ignore: unused_element
class _EmbedChoice extends StatelessWidget {
  const _EmbedChoice({required this.embed, required this.onChanged});

  final bool embed;
  final ValueChanged<bool> onChanged;

  /// لمسة دهب لحظة بعد اختيار اللغة: بتقول «السؤال اللي بعده هنا».

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, bool value) {
      final on = embed == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on
                  ? SafiColors.gold.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: on
                    ? SafiColors.gold.withValues(alpha: 0.55)
                    : SafiColors.edge,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: on ? SafiColors.gold : SafiColors.muted,
              ),
            ),
          ),
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Colors.transparent),
      ),
      child: Row(
        children: <Widget>[
          chip('ملف جنب الفيديو', false),
          const SizedBox(width: 8),
          chip('جوّه الفيديو', true),
        ],
      ),
    );
  }
}

class _SubtitleSwitchRow extends StatelessWidget {
  const _SubtitleSwitchRow({
    super.key,
    required this.on,
    required this.onChanged,
  });

  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    // المفتاح جنب النص مباشرة، والسطر كله بيتدوس. قبل كده النص في الأول
    // والمفتاح على الطرف التاني بمسافة فاضية كبيرة بينهم.
    return InkWell(
      onTap: () => onChanged(!on),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.subtitles_outlined,
              size: 21,
              color: on ? SafiColors.gold : SafiColors.muted,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                'عاوز الفيديو مترجم؟',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: on ? SafiColors.text : SafiColors.muted,
                ),
              ),
            ),
            const SizedBox(width: 12),
            SafiToggle(
              on: on,
              onChanged: onChanged,
              semanticKey: const ValueKey<String>('subtitle-switch'),
            ),
          ],
        ),
      ),
    );
  }
}

/// بلوك مفتاح واحد: عنوان، شرح تحته، ومفتاح على الشمال.
class _SubtitleToggleBlock extends StatelessWidget {
  const _SubtitleToggleBlock({
    required this.blockKey,
    required this.title,
    required this.caption,
    required this.on,
    required this.onChanged,
  });

  final Key blockKey;
  final String title;
  final String caption;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: on ? 0.05 : 0.03),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: on
                ? SafiColors.gold.withValues(alpha: 0.45)
                : SafiColors.line,
          ),
        ),
        // المفتاح جنب الكلام مش على الطرف التاني: الاتنين قطة واحدة،
        // والسطر كله بيتدوس.
        child: InkWell(
          onTap: () => onChanged(!on),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: on ? SafiColors.text : SafiColors.muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SafiToggle(
                      on: on,
                      onChanged: onChanged,
                      semanticKey: blockKey,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  caption,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: SafiColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// اختيار ترجمة واحدة: صف هادي، المختار بس هو اللي دهب.
class _SubtitleChoice extends StatelessWidget {
  const _SubtitleChoice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.sub,
    this.expand = false,
  });

  /// صف الزرار (إظهار/إخفاء باقي الترجمات) مش تركة: شكل مختلف.
  final bool expand;

  final String label;

  /// سطر صغير تحت الاسم، زي اللي في صفوف الجودة: «مترجمة من العربية».
  final String? sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(
              expand
                  ? Icons.unfold_more_rounded
                  : (selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded),
              size: 16,
              color: expand || selected
                  ? SafiColors.gold
                  : SafiColors.muted.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? SafiColors.gold
                          : SafiColors.text.withValues(alpha: 0.85),
                    ),
                  ),
                  if (sub != null && sub!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        sub!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: SafiColors.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// اللغات اللي بتتعرض في الشيت: أول `limit`، ومعاها الاختيار الحالي لو كان
/// برّه الأول، عشان اللي اختار لغة مايلاقيهاش ضاعت.
/// اللي بيتعرض في القايمة: العربي والإنجليزي بس، والباقي بعد الزرار.
///
/// [all] معناها المستخدم دوس «إظهار باقي الترجمات». التركة المختارة بتفضل
/// ظاهرة دايمًا، وإلا الاختيار يختفي من تحت إيده.
List<SubtitleTrack> _visibleTracks(
  List<SubtitleTrack> tracks, {
  required bool all,
  required int limit,
  SubtitleTrack? chosen,
}) {
  final base = all ? tracks : primarySubtitleTracks(tracks);
  final head = base.take(limit).toList();
  if (chosen != null && !head.any((track) => track.id == chosen.id)) {
    head.add(chosen);
  }
  return head;
}

/// فيه ترجمات أكتر من اللي في القايمة المصغّرة؟
bool _hasMoreTracks(List<SubtitleTrack> tracks) =>
    extraSubtitleTracks(tracks).isNotEmpty;

/// فيديو طويل: الإظهار بيعيد ترميز كل الصورة، فالتكلفة بتكبر مع المدة.
bool _longVideo(MediaInfo media) {
  return media.durationSeconds >= 45 * 60;
}
