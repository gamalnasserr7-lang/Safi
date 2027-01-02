import 'dart:io';

import '../format_utils.dart';
import '../services/subtitles.dart';
import '../services/title_clean.dart';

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
    this.hasAudio = false,
    this.playUrl,
    this.codec = '',
    this.itag = '',
    this.mimeType = '',
    this.codecs = '',
    this.initRange = '',
    this.indexRange = '',
    this.bandwidth,
    this.userAgent = '',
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

  /// الستريم ده جواه صوت: ساعتها مش محتاج دمج مع مسار صوت منفصل.
  final bool hasAudio;

  /// رابط تشغيل مباشر (للمشاهدة قبل التنزيل) للستريم اللي جواه صوت.
  /// بينتهي بعد ساعات، فمش بيتحفظ ولا بيتخزن.
  final String? playUrl;

  /// كوديك الفيديو: avc1 (H.264) أو vp9 أو av01. فاضي لو مش معروف.
  ///
  /// ليه: أجهزة كتير مابتقدرش تفك av01، والمشغّل بيفشل بعد ما التحميل
  /// بينجح. الاختيار بقى بيفضّل H.264، والسطر في الأثر بيقول الكوديك.
  final String codec;

  /// رقم الـitag الأصلي (136/140...) لو الصف جه من رد InnerTube.
  final String itag;

  /// نوع الوسائط كامل (video/mp4) وكوديكس الـDASH (avc1.64001f).
  final String mimeType;
  final String codecs;

  /// نطاقات البايت اللي بتخلي رابط googlevideo التدريجي يتقرأ كـDASH من غير
  /// تنزيل الملف كله: أول بايتات الموبف (init) وفهرس المقاطع (index).
  final String initRange;
  final String indexRange;

  /// معدل البت بالبايت/ثانية.
  final int? bandwidth;

  /// الـUA اللي الرابط ده اتصدر عشانه. التنزيل المباشر بيرجّع 403 لو
  /// اتبعت UA تاني، فبيتبعت زي ما هو مع الطلب.
  final String userAgent;

  /// قراءة خيار جودة من حدث المحرك (تحديث القايمة بعد الفحص الأول).
  factory FormatOption.fromMap(Map<String, dynamic> map) => FormatOption(
        id: map['id'] as String? ?? '',
        label: map['label'] as String? ?? '',
        sub: map['sub'] as String? ?? '',
        kind: map['kind'] == 'audio' ? FormatKind.audio : FormatKind.video,
        sizeBytes: (map['sizeBytes'] as num?)?.toInt(),
        height: (map['height'] as num?)?.toInt(),
        formatId: map['formatId'] as String?,
        audioFormat: map['audioFormat'] as String?,
        audioQuality: map['audioQuality'] as String?,
        hasAudio: map['hasAudio'] == true,
        playUrl: (map['playUrl'] as String?)?.isEmpty == true ? null : map['playUrl'] as String?,
        codec: (map['codec'] ?? map['vcodec'] ?? '').toString(),
        itag: (map['itag'] ?? '').toString(),
        mimeType: (map['mimeType'] ?? '').toString(),
        codecs: (map['codecs'] ?? '').toString(),
        initRange: (map['initRange'] ?? '').toString(),
        indexRange: (map['indexRange'] ?? '').toString(),
        bandwidth: (map['bandwidth'] as num?)?.toInt(),
        userAgent: (map['userAgent'] as String?) ?? '',
      );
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
    this.limited = false,
    this.subtitles = const <SubtitleTrack>[],
    this.captionsChecked = true,
    this.clientSet = '',
    this.clientTier = '',
  });

  final String title;
  final String uploader;
  final String source;
  final int durationSeconds;
  final String? thumbnailUrl;
  final List<FormatOption> formats;
  final bool isDemo;

  /// يوتيوب رجّع قايمة جودات قصيرة للفيديو ده (استخراج محدود). التنزيل
  /// شغال، بس القايمة أقصر من المعتاد وده بيبان للمستخدم بصراحة.
  final bool limited;

  /// ترجمات الفيديو من نفس الاستخراج اللي جاب الجودات.
  final List<SubtitleTrack> subtitles;

  /// إحنا متأكدين من قايمة الترجمات؟
  ///
  /// العميل اللي فاز بيرجّع أحيانًا بيانات من غير ترجمات، وبنبعت سؤال تاني
  /// لعميل تاني. لحد ما يرد، `false` معناها «لسه بندوّر» مش «مفيش ترجمة» —
  /// الفرق ده هو اللي كان بيخلي الشيت يقول «الفيديو ده مفيهوش ترجمة» لفيديو
  /// عنده تسع لغات.
  final bool captionsChecked;

  /// مجموعة عملاء يوتيوب اللي جابت الاستخراج ده (مثال: "android_vr,tv" أو
  /// "web"). أصل كل رابط تشغيل بيتبني عليها.
  final String clientSet;

  /// "preferred" أو "fallback". العميل web مش مطلوب منه PO Token من يوتيوب
  /// (بقرار منه) لكنه بيطلبه، فالرابط الجاي منه أقل ثقة من android_vr/tv.
  final String clientTier;
}

/// دمج حدث تحديث الجودات في بيانات الفيديو المعروضة.
///
/// الحدث بييجي من عميل تاني رجّع صورة أكمل. المشكلة اللي كانت بتضيّع
/// الترجمات: الدمج القديم كان بيبني `MediaInfo` جديد من غير ما يمرّر
/// `subtitles`، فأول تحديث من أي عميل كان بيمسح قايمة اللغات اللي الفحص
/// رجّعها، والواجهة تقول «الفيديو ده مفيهوش ترجمة» لكل فيديو.
///
/// القاعدة هنا: الترجمات بتيجي من الحدث لو بعتها، وإلا بتفضل زي ما هي.
MediaInfo mergeFormatsEvent(MediaInfo media, Map<String, dynamic> event) {
  final rawFormats = event['formats'];
  final formats = rawFormats is List
      ? rawFormats
          .whereType<Map>()
          .map((entry) => FormatOption.fromMap(Map<String, dynamic>.from(entry)))
          .toList()
      : media.formats;
  final incoming = subtitleTracksFromPayload(event['subtitles']);
  return MediaInfo(
    title: media.title,
    uploader: media.uploader,
    source: media.source,
    durationSeconds: media.durationSeconds,
    thumbnailUrl: media.thumbnailUrl,
    formats: formats,
    isDemo: media.isDemo,
    limited: event['limited'] == true,
    subtitles: incoming ?? media.subtitles,
    // حالة «إحنا متأكدين من قايمة الترجمات» بتفضل زي ما هي: حدث جودات
    // عادي ماينفعش يخلي فيديو يبان كأنه اتأكد إنه مفيهوش ترجمة.
    captionsChecked: media.captionsChecked || (incoming?.isNotEmpty ?? false),
  );
}

/// حدث ترجمات وصل بعد ما الفيديو ظهر: بيدمج مع اللي على الشاشة، مش
/// بيستبدله.
///
/// السبب: تركات InnerTube بتوصل أول (مع الكارت)، وتركات المحرك بعدها. لو
/// الحدث استبدل القايمة، صف InnerTube اللي المستخدم شايفه يختفي فجأة. فبندمج:
/// تركات الحدث (المحرك) الأول، وبعدها اللي كان موجود — والدمج نفسه في
/// `mergeSubtitleSources` بنفس قواعد الشيت.
MediaInfo mergeCaptionsEvent(MediaInfo media, List<SubtitleTrack> eventTracks, {required bool checked}) {
  return MediaInfo(
    title: media.title,
    uploader: media.uploader,
    source: media.source,
    durationSeconds: media.durationSeconds,
    thumbnailUrl: media.thumbnailUrl,
    formats: media.formats,
    isDemo: media.isDemo,
    limited: media.limited,
    subtitles: mergeSubtitleSources(eventTracks, media.subtitles),
    captionsChecked: checked || eventTracks.isNotEmpty || media.captionsChecked,
  );
}

/// حالة التنزيل. `queued` و`paused` اتضافوا مع الطابور، والقراءة من السجل
/// القديم بتشتغل عادي لأن الأسماء القديمة لسه موجودة زي ما هي.
enum DownloadPhase { queued, running, paused, done, failed, cancelled }

class DownloadItem {
  /// الترجمة موجودة فعلًا على القرص؟ المسار لوحده مش دليل: الصف كان
  /// بيقول «الترجمة معاها» وملف الترجمة مش موجود.
  bool get subtitleOnDisk =>
      subtitlePath != null && File(subtitlePath!).existsSync();

  /// لغة الترجمة المحفوظة، من اسم الملف نفسه.
  String get subtitleLanguage => subtitleLanguageLabel(subtitlePath);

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
    this.durationSeconds,
    this.trimStart,
    this.trimEnd,
    this.trimByEngine = false,
    this.stagingKey,
    this.extras = const <DownloadOption>[],
    this.subtitle,
    this.subtitlePath,
    this.transcriptPath,
    this.pdfName,
    this.subtitleTracks = const <SubtitleTrack>[],
    this.thumbnailUrl,
    this.thumbPath,
    this.videoId,
    this.embedSubtitle = false,
    this.subtitleEmbedded = false,
    this.hardSubtitle = false,
    this.saveTranscript = true,
    this.playUrl,
    this.audioUrl,
    this.friendlyMessage = false,
    this.tappedAt,
    this.clientSet = '',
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

  /// المستخدم طلب إظهار الترجمة في الصورة (اختياري، افتراضيًا مقفول):
  /// بتبقى جزء من البكسلات، فبتظهر في المعرض وواتساب.
  final bool hardSubtitle;

  /// المستخدم طلب ملف النص والترجمة (.txt) مع التنزيل. مقفول = مفيش ملف
  /// نص، والترجمة بتفضل ملف .srt جنب الفيديو.
  final bool saveTranscript;

  /// بيانات كافية لإعادة المحاولة بعد ما التطبيق يتقفل ويتفتح.
  final String? url;

  /// رابط الصف الجاي من رد InnerTube (مفيش formatId): التنزيل بيمشي على
  /// مسار الفيديو + الصوت + الدمج، والرابطين دول هما اللي بيتنزّلوا.
  final String? playUrl;

  /// رابط مسار الصوت اللي بيتدمج مع [playUrl].
  final String? audioUrl;

  /// [message] جملة للمستخدم جاهزة (زي جمل فشل الدمج) مش نص خطأ خام.
  /// الكارت بيعرضها زي ما هي بدل ما يخبّيها ورا «متوقف».
  bool friendlyMessage;

  /// العنصر خد مكانه في الطابور والمحرك لسه مابعتش أول حدث: الصف بيقول
  /// «بيبدأ» بدل ما يدّعي إنه بينزل على 0% من غير سرعة.
  bool starting = false;

  /// لحظة الدوس على «تنزيل»: منها بنقيس لحد أول حدث تقدّم حقيقي.
  ///
  /// مش `final` عن قصد: صف جماعي (أو من قايمة) بيستنى دوره في الطابور،
  /// فالساعة بتبدأ لما يبدأ فعلًا — مش وقت الدوس على «تنزيل الكل».
  DateTime? tappedAt;

  /// أول حدث جه من المحرك (مللي من الدوسة). `null` يعني لسه.
  int? ackMs;

  /// الفحص لقى إن ملف الخزنة مش موجود على الجهاز. الصف بيفضل، والعلم ده
  /// هو اللي بيقول للمستخدم ليه مش قادر يفتحه.
  bool missingOnDevice = false;

  /// اتقال للمستخدم مرة إن الاستكمال فشل والتنزيل بدأ من الأول.
  bool resumeResetNoted = false;

  /// اتسجل DOWNLOAD_START للعنصر ده مرة واحدة.
  bool firstEventLogged = false;

  /// مجموعة عملاء يوتيوب اللي جابت روابط العنصر (android_vr,tv / web).
  /// المسار السريع بيستخدمها في التقرير، والـUA اللي اتصدر عشانه الرابط.
  final String clientSet;

  /// المسار الفعلي اللي نزّل الملف: fast_http (مباشر) أو yt_dlp (المحرك).
  /// بيتكتب من أول حدث من الكوتلن، والتقرير بيقول الحقيقة منه.
  String transport = '';

  /// لحظة ما العنصر بقى شغّال فعلًا (بدأ المحرك عليه).
  DateTime? runningSince;

  /// اتسجل سطر DOWNLOAD_STALL للعنصر ده مرة واحدة.
  bool stallLogged = false;

  /// آخر مرحلة قالها المحرك (`merged: publish` …)، وفاضية لو لسه مفيش.
  String stage = '';

  /// آخر رقم بايتات وصّل المحرك، لو بعته.
  int? downloadedBytes;

  /// آخر سطر من المحرك بعد تنضيف الروابط: بيتكتب في سطر الواقف على 0%.
  String lastLine = '';

  /// القص شغّال دلوقتي: الصف بيقول «بيقص الفيديو…» بدل «تم» وهو لسه بيقص.
  bool trimming = false;
  /// القص اتعمل بعد التنزيل (مش المحرك). ساعتها الكيوات بتتزح للمقطع حتى لو
  /// المحرك كان هيقص.
  bool trimDoneInPost = false;

  /// المرحلة المحلية بعد النقل (دمج/قص/إظهار/تجهيز نهائي): الشريط ثابت على
  /// ٩٩ والصف بيقول المرحلة بدل ما يبان واقف.
  String postStage = '';

  /// مرحلة التجهيز قبل أول بايت: resolve / fallback / fast_done / extract.
  /// الشريط بيمشي من غير نسبة والكلمة بتقول بيعمل إيه.
  String prepStage = '';

  /// تقدّم المرحلة المحلية نفسها (٠..٩٩) لما يكون فيها شغل طويل (قص بإعادة
  /// ترميز). بيتعرض جنب اسم المرحلة، والشريط الأساسي بيفضل على ٩٩ — عشان
  /// ماينزلش من ٩٩ لصفر ويبان كأن التنزيل رجع لورا.
  double? postPercent;

  /// الترجمة اتعملت خلاص للعنصر ده (جلب + حفظ + إظهار أو ملف جنبه):
  /// العنصر الواحد بيعملها مرة واحدة، مش مرتين.
  bool subtitleDone = false;

  /// معرّف يوتيوب (١١ حرف): بيفضل مع العنصر عشان الترجمة تقدر تجيب رابط
  /// جديد لو الرابط المحفوظ انتهى (403/410) وهو في الطابور.
  /// رابط الصورة المصغّرة زي ما جه وقت التنزيل. بيتحفظ مع العنصر عشان
  /// صف «تم التنزيل» يعرض الصورة بدل أيقونة عامة بعد إعادة التشغيل كمان.
  /// مفيش تحميل للصورة في السكة: فشلها مش بيفشّل التنزيل.
  final String? thumbnailUrl;

  /// صورة الغلاف محفوظة على القرص (نزّلها المحرك مع الفيديو، أو نزّلها
  /// التطبيق من رابط الفحص). موجودة = الصف بيعرضها من الملف مباشرة،
  /// من غير نت ومن غير ما يفتحها من جديد.
  String? thumbPath;

  /// العنصر جوه الخزنة: مش بيظهر في مكتبة التنزيلات، والملف نفسه اتنقل
  /// لمساحة التطبيق الخاصة واتشال من الجاليري والتنزيلات.
  bool inVault = false;

  final String? videoId;

  /// الترجمة تتحط جوّه الفيديو (mov_text/MKV) بدل ملف جنبه.
  final bool embedSubtitle;

  /// الترجمة اتحطت جوّه الفيديو فعلًا.
  bool subtitleEmbedded;
  final String? formatId;
  final int? height;
  final FormatKind? kind;
  final String? audioFormat;
  final String? audioQuality;

  /// مكان الملف بعد ما اتحفظ، لو التنزيل خلص.
  String? savedPath;
  bool isAudio;

  /// صف «نص فقط»: ملف نص، مفيش ميديا. البادج والعدّادات والأكشنز بتقراها.

  /// مدة الفيديو بالثواني: بتتكتب في ترويسة ملف النص، ومتاحة للصف.
  /// المدة بتتحدّث بعد القص: الرقم القديم بيبقى مدة الفيديو الكامل.
  int? durationSeconds;

  /// حدود المقطع المطلوب بالثواني. بتتحفظ مع العنصر عشان تعيش بعد إعادة
  /// التشغيل، وتتطبق على كل مسارات التنزيل (مش على مسار yt-dlp بس).
  final int? trimStart;
  final int? trimEnd;

  /// المحرك نفسه نزّل المقطع بقص (`--download-sections`): مفيش قص تاني
  /// بعد التنزيل، وإلا المقطع يتقص مرتين.
  final bool trimByEngine;

  bool get hasTrim => trimStart != null && trimEnd != null && trimEnd! > trimStart!;

  /// الحجم المتوقع وقت الاختيار. بيتحفظ عشان فحص المساحة يشتغل للعنصر
  /// اللي بيبدأ من الطابور أو بعد ما التطبيق يتقفل ويتفتح.
  int? expectedBytes;

  /// خيارات إضافية بتتنفّذ مع التنزيل: ترجمة، أو جزء محدد من الفيديو.
  final List<DownloadOption> extras;

  /// الترجمة اللي المستخدم اختارها في شيت الجودة. نفس مصدر الترجمات اللي
  /// المشغّل بيستخدمه، ومختارة قبل التنزيل مش بعده.
  SubtitleTrack? subtitle;

  /// مسار ملف الترجمة بعد ما اتحفظ جنب الفيديو.
  String? subtitlePath;

  /// ملف النص الكامل (`.txt`) اللي اتحفظ في Documents/Safi: مساره أو
  /// الـcontent URI بتاعه. بيتحفظ مع التنزيل، فبيظهر بعد إعادة التشغيل.
  String? transcriptPath;

  /// اسم آخر ملف PDF اتحفظ للعنصر ده (جوّه مجلد الترجمات). بيتستخدم
  /// عشان زرار الـPDF يفتح المجلد اللي الملف فيه بدل ما يعمل ملف تاني.
  String? pdfName;

  /// كل الترجمات اللي كانت متاحة للفيديو وقت التنزيل. بتتحفظ عشان تقدر
  /// تضيف ترجمة لملف نزل خلاص من غير ما تفحص الرابط تاني.
  final List<SubtitleTrack> subtitleTracks;

  /// حالة الترجمة بعد ما التنزيل يخلص: null (مطلبتش)، أو 'manual'
  /// (ترجمة منشورة)، أو 'auto' (ترجمة يوتيوب التلقائية)، أو 'none' (مطلوبة
  /// ومفيش).

  /// مسار ملف الترجمة اللي نزل، لو فيه.

  /// التنزيل خلص والمحرك بيدمج الصورة والصوت دلوقتي (مش بيتحفظ في السجل).
  bool merging = false;

  /// المحرك قديم وبيتحدّث دلوقتي قبل محاولة تانية.
  bool updatingEngine = false;

  /// عدد مرات إعادة المحاولة التلقائية في الخلفية (قبل ما نعرض أي حاجة).
  int autoRetries = 0;

  /// الصف بيعيد المحاولة لوحده دلوقتي.
  bool retrying = false;

  /// النت قطع والتنزيل مستني رجوعه (المحرك بيكمّل من نفس النقطة).
  bool waitingNetwork = false;

  /// نزل ملف واحد جاهز بدل الدمج، يعني جودة أقل من اللي اتطلبت.
  bool lowerQuality = false;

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
        'durationSeconds': durationSeconds,
        'trimStart': trimStart,
        'trimEnd': trimEnd,
        'trimByEngine': trimByEngine,
        'savedPath': savedPath,
        'isAudio': isAudio,
        'expectedBytes': expectedBytes,
        'stagingKey': stagingKey,
        'extras': extras.map((option) => option.toJson()).toList(),
        'subtitleCode': subtitle?.code,
        'subtitleName': subtitle?.name,
        'subtitleAuto': subtitle?.auto,
        'subtitleUrl': subtitle?.url,
        // الترجمة المطلوبة واللغة الأصلية لازم يفضلوا محفوظين: الطابور
        // بيعيد المحاولة بعد إعادة التشغيل، والرابط المحفوظ بيكون انتهى.
        'subtitleTranslateTo': subtitle?.translateTo,
        'subtitleTranslatable': subtitle?.translatable,
        'subtitleEmbedded': subtitleEmbedded,
        'videoId': videoId,
        'thumbnailUrl': thumbnailUrl,
        'thumbPath': thumbPath,
        'inVault': inVault,
        'playUrl': playUrl,
        'audioUrl': audioUrl,
        'embedSubtitle': embedSubtitle,
        'subtitlePath': subtitlePath,
        'transcriptPath': transcriptPath,
        'pdfName': pdfName,
        'subtitleTracks': subtitleTracks
            .map((track) => <String, dynamic>{
                  'code': track.code,
                  'name': track.name,
                  'auto': track.auto,
                  'url': track.url,
                  'translatable': track.translatable,
                  'translateTo': track.translateTo,
                })
            .toList(),
      };

  /// كل الترجمات المحفوظة مع العنصر (ممكن تكون فاضية).
  static List<SubtitleTrack> _tracksFromJson(Map<String, dynamic> json) {
    final raw = json['subtitleTracks'];
    if (raw is! List) return const <SubtitleTrack>[];
    final tracks = <SubtitleTrack>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final track = SubtitleTrack.fromMap(Map<String, dynamic>.from(entry));
      if (track.code.isEmpty) continue;
      tracks.add(track);
    }
    return tracks;
  }

  /// الترجمة المحفوظة مع العنصر، أو null لو العنصر اتنزّل من غير ترجمة.
  static SubtitleTrack? _subtitleFromJson(Map<String, dynamic> json) {
    final code = json['subtitleCode'];
    if (code is! String || code.trim().isEmpty) return null;
    final url = json['subtitleUrl'];
    return SubtitleTrack(
      code: code,
      name: json['subtitleName'] is String ? json['subtitleName'] as String : code,
      auto: json['subtitleAuto'] == true,
      url: url is String && url.isNotEmpty ? url : null,
      translatable: json['subtitleTranslatable'] == true,
      translateTo: json['subtitleTranslateTo'] is String &&
              (json['subtitleTranslateTo'] as String).isNotEmpty
          ? json['subtitleTranslateTo'] as String
          : null,
    );
  }

  /// قراءة متسامحة: أي حقل ناقص أو نوعه غلط بياخد قيمة افتراضية بدل ما
  /// القراءة كلها تفشل.
  factory DownloadItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawPercent = json['percent'];
    final rawPhase = json['phase'];
    final percent = rawPercent is num ? rawPercent.toDouble() : 0.0;
    final phaseName = rawPhase is String ? rawPhase : '';
    final item = DownloadItem(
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
      durationSeconds: json['durationSeconds'] is num
          ? (json['durationSeconds'] as num).toInt()
          : null,
      trimStart: json['trimStart'] is num ? (json['trimStart'] as num).toInt() : null,
      trimEnd: json['trimEnd'] is num ? (json['trimEnd'] as num).toInt() : null,
      trimByEngine: json['trimByEngine'] == true,
      savedPath: json['savedPath'] is String ? json['savedPath'] as String : null,
      isAudio: json['isAudio'] == true,
      expectedBytes: json['expectedBytes'] is num ? (json['expectedBytes'] as num).toInt() : null,
      subtitle: _subtitleFromJson(json),
      videoId: json['videoId'] is String ? json['videoId'] as String : null,
      thumbnailUrl: json['thumbnailUrl'] is String &&
              (json['thumbnailUrl'] as String).trim().isNotEmpty
          ? json['thumbnailUrl'] as String
          : null,
      thumbPath: json['thumbPath'] is String &&
              (json['thumbPath'] as String).trim().isNotEmpty
          ? json['thumbPath'] as String
          : null,
      embedSubtitle: json['embedSubtitle'] == true,
      subtitleEmbedded: json['subtitleEmbedded'] == true,
      playUrl: json['playUrl'] is String ? json['playUrl'] as String : null,
      audioUrl: json['audioUrl'] is String ? json['audioUrl'] as String : null,
      subtitlePath: json['subtitlePath'] is String ? json['subtitlePath'] as String : null,
      transcriptPath:
          json['transcriptPath'] is String ? json['transcriptPath'] as String : null,
      pdfName: json['pdfName'] is String ? json['pdfName'] as String : null,
      subtitleTracks: _tracksFromJson(json),
      stagingKey: json['stagingKey'] is String ? json['stagingKey'] as String : null,
      extras: json['extras'] is List
          ? (json['extras'] as List)
              .map(DownloadOption.fromJson)
              .whereType<DownloadOption>()
              .toList()
          : const <DownloadOption>[],
    );
    item.inVault = json['inVault'] == true;
    return item;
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
    this.viewCount,
  });

  final String id;
  final String title;
  final String url;
  final String thumbnailUrl;
  final int? durationSeconds;
  final String uploader;
  final int? viewCount;

  factory SearchResult.fromMap(Map<String, dynamic> map) {
    final id = (map['id'] as String?) ?? '';
    final uploader = (map['uploader'] as String?) ?? '';
    final duration = (map['duration'] as num?)?.toInt();
    return SearchResult(
      id: id,
      // نفس التنضيف بتاع الفحص: نتايج البحث بتيجي من نفس المحرك.
      title: cleanMediaTitle(
        map['title'] as String?,
        uploader: uploader,
        durationSeconds: duration ?? 0,
      ),
      url: (map['url'] as String?)?.trim().isNotEmpty == true
          ? map['url'] as String
          : 'https://www.youtube.com/watch?v=$id',
      thumbnailUrl: (map['thumbnail'] as String?)?.trim().isNotEmpty == true
          ? map['thumbnail'] as String
          : 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
      durationSeconds: duration,
      uploader: uploader,
      viewCount: (map['viewCount'] as num?)?.toInt(),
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
    // مقفول افتراضيًا: التنزيل على أي شبكة، والمستخدم هو اللي يفعّله.
    this.wifiOnly = false,
    // مفتوح افتراضيًا: أول ما يرجع للتطبيق وفيه رابط منسوخ، البانر بيظهر لوحده.
    this.clipboardDetection = true,
    // تخطي باللمس في المشغّل: الرقم = ثواني القفزة، وصفر = مقفول.
    // الافتراضي ١٠ ثانية: القيمة صفر كانت بتخلّي الدوسة المزدوجة ماتعملش
    // حاجة على تثبيت جديد، والميزة كانت موجودة ومش متاحة. «مقفول» لسه
    // اختيار صريح في قايمة المشغّل، والقيمة المحفوظة ٠ بتفضل مقفولة.
    this.tapSeekSeconds = 10,
    // «صوت في الخلفية»: كان بيتحفظ في شاشة المشغّل، فقفل الشاشة أو إعادة
    // إنشاء النشاط كان بيرجّعه مقفول والصوت يقف. بقى إعداد محفوظ.
    this.backgroundAudio = false,
    this.concurrency = 1,
    // لغة الترجمة المختارة مرة واحدة من الإعدادات: 'none' يعني بدون.
    this.revision = currentRevision,
  });

  final String folder;
  final String defaultQuality;
  final bool wifiOnly;
  final bool clipboardDetection;

  /// ثواني القفزة لما المستخدم يدوس على جنب الفيديو. صفر = الميزة مقفولة.
  final int tapSeekSeconds;

  /// الصوت يكمّل والشاشة مقفولة: إعداد محفوظ، مش حالة شاشة.
  final bool backgroundAudio;

  /// عدد التنزيلات في نفس الوقت (١ إلى ٥).
  final int concurrency;

  /// لغة الترجمة الافتراضية: none / arabic / english / auto.

  /// رقم شكل الإعدادات المحفوظة. بيزيد لما بنغيّر قيمة افتراضية، عشان
  /// الأجهزة اللي عندها إعدادات قديمة تاخد التغيير مرة واحدة بس، وبعدها
  /// اختيار المستخدم هو اللي يتحكم.
  static const int currentRevision = 1;
  final int revision;

  AppSettings copyWith({
    String? folder,
    String? defaultQuality,
    bool? wifiOnly,
    bool? clipboardDetection,
    int? tapSeekSeconds,
    bool? backgroundAudio,
    int? concurrency,
    int? revision,
  }) {
    return AppSettings(
      folder: folder ?? this.folder,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      clipboardDetection: clipboardDetection ?? this.clipboardDetection,
      tapSeekSeconds: tapSeekSeconds ?? this.tapSeekSeconds,
      backgroundAudio: backgroundAudio ?? this.backgroundAudio,
      concurrency: concurrency ?? this.concurrency,
      revision: revision ?? this.revision,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'folder': folder,
        'defaultQuality': defaultQuality,
        'wifiOnly': wifiOnly,
        'clipboardDetection': clipboardDetection,
        'tapSeekSeconds': tapSeekSeconds,
        'backgroundAudio': backgroundAudio,
        'concurrency': concurrency,
        'revision': revision,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const defaults = AppSettings();
    final folder = json['folder'];
    final quality = json['defaultQuality'];
    // إعدادات محفوظة من قبل ما يبقى فيه رقم إصدار = ٠: بتاخد الافتراضيات
    // الجديدة مرة واحدة، وبعد كده رقم الإصدار بيثبّت اختيار المستخدم.
    final revision = json['revision'] is num ? (json['revision'] as num).toInt() : 0;
    final storedClipboard = json['clipboardDetection'] is bool
        ? json['clipboardDetection'] as bool
        : defaults.clipboardDetection;
    return AppSettings(
      folder: folder is String && folder.trim().isNotEmpty ? folder : defaults.folder,
      defaultQuality:
          quality is String && quality.trim().isNotEmpty ? quality : defaults.defaultQuality,
      wifiOnly: json['wifiOnly'] is bool ? json['wifiOnly'] as bool : defaults.wifiOnly,
      clipboardDetection:
          revision < AppSettings.currentRevision ? defaults.clipboardDetection : storedClipboard,
      tapSeekSeconds: json['tapSeekSeconds'] is num
          ? (json['tapSeekSeconds'] as num).toInt().clamp(0, 60)
          : defaults.tapSeekSeconds,
      backgroundAudio: json['backgroundAudio'] == true,
      concurrency: json['concurrency'] is num
          ? (json['concurrency'] as num).toInt().clamp(1, 2)
          : defaults.concurrency,
      revision: AppSettings.currentRevision,
    );
  }
}

/// محاولة تنزيل فاشلة، محفوظة لصفحة الأدمن.
///
/// المستخدم العادي بيشوف جملة ودّية واحدة على الكارت؛ التفاصيل الخام
/// (المرحلة، الـselector، رسالة المحرك) بتتحفظ هنا وتتعرض في صفحة الأدمن بس.
class DiagRecord {
  const DiagRecord({
    required this.at,
    required this.title,
    required this.stage,
    required this.selector,
    required this.message,
  });

  final DateTime at;
  final String title;
  final String stage;
  final String selector;
  final String message;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'at': at.toIso8601String(),
        'title': title,
        'stage': stage,
        'selector': selector,
        'message': message,
      };

  static DiagRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final at = DateTime.tryParse(raw['at'] as String? ?? '');
    if (at == null) return null;
    String text(Object? value) => value is String ? value : '';
    return DiagRecord(
      at: at,
      title: text(raw['title']),
      stage: text(raw['stage']),
      selector: text(raw['selector']),
      message: text(raw['message']),
    );
  }
}
