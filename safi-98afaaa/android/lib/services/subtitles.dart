import 'dart:math' as math;

import 'dart:io';

import 'dart:convert';

/// فشل جلب ملف الترجمة من مصدر مش يوتيوب (فيسبوك وغيره).
///
/// يوتيوب ليه جملتيه هو («يوتيوب مارجّعش الترجمة دي…» / «الترجمة دي جت
/// فاضية…»)، لأن الرد الفاضي من timedtext ليه معنى معروف. المصادر التانية
/// مسارها مختلف، فالجملة محايدة ومابتتكلمش عن مصدر مش متأكدين منه.
const String subtitleFetchFailedMessage = 'مش قادر أجيب ملف الترجمة ده.';

/// ترجمة واحدة موجودة للفيديو، من نفس استخراج المحرك اللي جاب الجودات.
class SubtitleTrack {
  /// التركة قابلة للعرض في المشغّل؟ لازم رابط فعلي: قايمة اللغات ممكن
  /// تكون موجودة والرابط ناقص، وساعتها التنزيل بيمشي (المحرك بيجيب الملف)
  /// لكن المشغّل مالوش حاجة يعرضها.
  bool get playable => (url ?? '').trim().isNotEmpty;


  const SubtitleTrack({
    required this.code,
    required this.name,
    this.auto = false,
    this.url,
    this.translatable = false,
    this.translateTo,
    this.filePath,
  });

  final String code;
  final String name;
  final bool auto;
  final String? url;

  /// ترجمة على الجهاز جنب الفيديو (ملف .vtt أو .srt). بتتقري من الملف
  /// مباشرة بدل ما تتنزّل من رابط.
  final String? filePath;

  /// يوتيوب بيقول إن اللغة دي ينفع تترجم منها. من غير العلم ده مابنطلبش
  /// ترجمة، لأن الطلب بيرجع فاضي أو خطأ.
  final bool translatable;

  /// لغة الترجمة المطلوبة (tlang)، لو المستخدم اختار يترجم.
  final String? translateTo;

  /// مفتاح التمييز: نفس اللغة مترجمة ولا لأ.
  String get id =>
      translateTo == null || translateTo!.isEmpty ? code : '$code>$translateTo';

  String get label {
    final base = subtitleLanguageName(code, name);
    final translated = translateTo;
    if (translated != null && translated.isNotEmpty) {
      return '${subtitleLanguageName(translated, translated)} (مترجمة)';
    }
    return auto ? '$base · تلقائي' : base;
  }

  /// اسم اللغة اللي بيتعرض كبير في الصف: لغة الترجمة لو مترجمة، وإلا
  /// لغة التركة نفسها.
  String get title => translateTo != null && translateTo!.isNotEmpty
      ? subtitleLanguageName(translateTo!, translateTo!)
      : subtitleLanguageName(code, name);

  /// السطر الصغير تحت الاسم: من أي لغة جاية الترجمة، أو إنها تلقائية.
  String? get note {
    if (translateTo != null && translateTo!.isNotEmpty) {
      return 'مترجمة من ${subtitleLanguageName(code, name)}';
    }
    return auto ? 'تلقائي' : null;
  }

  /// نفس اللغة، مترجمة للغة تانية. بترجّع null لو اللغة مش قابلة للترجمة.
  SubtitleTrack? translatedTo(String language) {
    if (!translatable || language.trim().isEmpty) return null;
    return SubtitleTrack(
      code: code,
      name: name,
      auto: auto,
      url: url,
      translatable: translatable,
      translateTo: language,
    );
  }

  /// رابط الترجمة بصيغة محددة، ومترجم لو اتطلب.
  ///
  /// بيتقفل بـUri.replace مش بجمع نصوص: روابط يوتيوب فيها توقيع ومصادقة،
  /// وأي جمع نصي بيلخبطهم.
  String? urlFor({String fmt = 'srv3', String? language}) {
    final raw = url;
    if (raw == null || raw.trim().isEmpty) return null;
    final base = Uri.tryParse(raw.trim());
    if (base == null) return null;
    final query = <String, String>{...base.queryParameters};
    query['fmt'] = fmt;
    final target = language ?? translateTo;
    if (target != null && target.isNotEmpty) {
      if (!translatable) return null;
      query['tlang'] = target;
    } else {
      query.remove('tlang');
    }
    return base.replace(queryParameters: query).toString();
  }

  factory SubtitleTrack.fromMap(Map<String, dynamic> map) => SubtitleTrack(
    code: (map['code'] ?? '').toString(),
    name: (map['name'] ?? map['code'] ?? '').toString(),
    auto: map['auto'] == true,
    url: (map['url'] as String?)?.isEmpty == true
        ? null
        : map['url'] as String?,
    translatable: map['translatable'] == true,
    translateTo: (map['translateTo'] as String?)?.isEmpty == true
        ? null
        : map['translateTo'] as String?,
  );
}

/// اللغات اللي الفيديو عنده فعلًا:
/// * اللغة بتفضل موجودة حتى لو مفيش لينك مباشر: المحرك هو اللي بينزّل ملف
///   الترجمة بـ--sub-langs، واللينك للاحتياطي بس.
/// * نفس اللغة مرفوعة ومتلقائية = المرفوعة بس (مفيش لغة مرتين).
List<SubtitleTrack> usableSubtitleTracks(List<SubtitleTrack> all) {
  final out = <SubtitleTrack>[];
  final langs = <String>{};
  // المرفوعة الأول: لو نفس اللغة موجودة مرفوعة ومتلقائية، اللي تتعرض هي
  // المرفوعة. قبل كده الترتيب كان بيلعب دور، فلو التلقائية جت الأول في رد
  // يوتيوب كانت هي اللي تتعرض والترجمة الحقيقية تتشال.
  final ordered = <SubtitleTrack>[
    ...all.where((track) => !track.auto),
    ...all.where((track) => track.auto),
  ];
  for (final track in ordered) {
    // دردشة البث المباشر بتيجي في نفس القايمة باسم live_chat ومش ترجمة:
    // اختيارها كان بيدّي ملف فاضي والمستخدم يفتكر إن الترجمة بايظة.
    if (track.code.toLowerCase().startsWith('live_chat')) continue;
    final base = track.code.toLowerCase().split(RegExp(r'[-_]')).first;
    if (!langs.add(base)) continue;
    out.add(track);
  }
  return out;
}

/// نسخ مترجمة من تركة أصلية، لكل لغة في [translationLanguages].
///
/// مش بتتعرض في الواجهة لحد ما نتأكد على جهاز إن timedtext بيرجّع ترجمة
/// بـ`tlang` بالهوية اللي بنبعتها — عرض اختيار بيفشل عند الدوس عليه أسوأ من
/// عدم عرضه.
List<SubtitleTrack> translatedTracks(
  SubtitleTrack base,
  Map<String, String> translationLanguages,
) {
  if (!base.translatable || translationLanguages.isEmpty)
    return const <SubtitleTrack>[];
  final out = <SubtitleTrack>[];
  for (final entry in translationLanguages.entries) {
    final code = entry.key.trim();
    if (code.isEmpty || code == base.code) continue;
    out.add(
      SubtitleTrack(
        code: base.code,
        name: base.name,
        auto: base.auto,
        url: base.url,
        translatable: true,
        translateTo: code,
      ),
    );
  }
  return out;
}

/// دمج مصادر الترجمات: تركات المحرك الأول، وبعدها تركات InnerTube اللي
/// المحرك مارجّعش لغتها.
///
/// ليه InnerTube مسموح وخدمة النص لأ؟ لأن كل تركة من InnerTube معاها
/// `baseUrl` بنقدر ننزّلها بيه، فهي قابلة للتنزيل زي تركات المحرك بالظبط.
/// خدمة النص بتعرف لغات مش معانا رابطها، فصفها مش مضمون.
///
/// شرطين: التركة يكون معانا رابطها، واللغة ماتكونش موجودة أصلًا (المحرك
/// بيكسب لو الاتنين عندهم نفس اللغة).
List<SubtitleTrack> mergeSubtitleSources(
  List<SubtitleTrack> engine,
  List<SubtitleTrack> innerTube,
) {
  final out = <SubtitleTrack>[...engine];
  final seen = <String>{
    for (final track in engine)
      track.code.toLowerCase().split(RegExp(r'[-_]')).first,
  };
  for (final track in innerTube) {
    final url = track.url;
    if (url == null || url.trim().isEmpty) continue;
    final base = track.code.toLowerCase().split(RegExp(r'[-_]')).first;
    if (!seen.add(base)) continue;
    out.add(track);
  }
  return out;
}

/// اللغات اللي بنعرض ترجمة ليها لما الفيديو مش عنده اللغة دي بنفسه.
///
/// قايمة قصيرة مقصودة: كل لغة زيادة هي صف زيادة في الشيت، واللي بيظهر
/// لازم ينزل فعلًا. اللي مش موجود في القايمة دي بيوصل من المحرك نفسه لو
/// الفيديو عنده (يوتيوب بيرجّع الترجمات المترجمة كتركات جاهزة).
const List<String> subtitleTargetLanguages = <String>[
  'ar',
  'en',
  'fr',
  'de',
  'es',
  'tr',
];

/// اللغات اللي بنعرض الترجمة ليها: قايمة يوتيوب الحقيقية لو وصلت، وإلا
/// القايمة الثابتة.
///
/// يوتيوب بيرجّع `translationLanguages` مع رد المشغّل (ميّة لغة وأكتر في
/// الفيديوهات الكبيرة)، وكانت بتتحل وتترمي قبل ما توصل للشيت — فالمستخدم
/// كان بيلاقي لغة واحدة (لغات الفيديو نفسه) ومفيش حاجة تختار منها. القايمة
/// الثابتة فضلت احتياطي لما الرد مارجّعش حاجة.
List<String> subtitleTargetsFor(Map<String, String> translationLanguages) {
  if (translationLanguages.isEmpty) return subtitleTargetLanguages;
  final codes = <String>[];
  final seen = <String>{};
  for (final code in translationLanguages.keys) {
    final clean = code.trim().toLowerCase();
    if (clean.isEmpty || !seen.add(clean)) continue;
    codes.add(clean);
  }
  return codes.isEmpty ? subtitleTargetLanguages : codes;
}

/// اللغات المعروضة في الشيت.
///
/// القاعدة: لغة الفيديو نفسها الأول زي ما المحرك رجّعها، وبعدها صف مترجم
/// لكل لغة من [targets] **بس لو** الفيديو مش عنده اللغة دي بنفسه، و**بس
/// لو** فيه تركة المحرك قال إنها قابلة للترجمة. مفيش صف بيتعرض وهو مش
/// قابل للتنزيل: لو مفيش تركة قابلة للترجمة، مفيش صف مترجم خالص.
///
/// الترجمة بتتنزّل بلغة الترجمة نفسها (شوف subtitleOptions)، مش بلغة
/// المصدر، وده اللي بيخلي الصف اللي بيقول «الإنجليزية» ينزل إنجليزي فعلًا.
List<SubtitleTrack> withTranslations(
  List<SubtitleTrack> tracks, {
  List<String> targets = subtitleTargetLanguages,
}) {
  final out = <SubtitleTrack>[...tracks];
  if (tracks.isEmpty) return out;
  // أول تركة قابلة للترجمة: المرفوعة قبل التلقائية، لأن ترجمتها أدق.
  SubtitleTrack? source;
  for (final track in tracks) {
    if (!track.translatable) continue;
    if (source == null || (source.auto && !track.auto)) source = track;
  }
  if (source == null) return out;
  final present = <String>{
    for (final track in tracks)
      track.code.toLowerCase().split(RegExp(r'[-_]')).first,
  };
  for (final target in targets) {
    final code = target.trim().toLowerCase();
    if (code.isEmpty || present.contains(code)) continue;
    final translated = source.translatedTo(code);
    if (translated == null) continue;
    if (out.any((track) => track.id == translated.id)) continue;
    out.add(translated);
  }
  return out;
}

/// الترجمات المعروضة والشيت مقفول: العربي والإنجليزي بس.
///
/// القاعدة: القايمة المصغّرة عربي + إنجليزي، والباقي ورا «إظهار باقي
/// الترجمات». لو الفيديو أصله لغة تانية خالص، بنعرض أول اتنين متاحين عشان
/// الشيت مايفضلش فاضي، وأصل الفيديو نفسه بيبقى جوّه القايمة الموسّعة.
List<SubtitleTrack> primarySubtitleTracks(List<SubtitleTrack> tracks) {
  if (tracks.isEmpty) return const <SubtitleTrack>[];
  SubtitleTrack? arabic;
  SubtitleTrack? english;
  for (final track in tracks) {
    final target = (track.translateTo ?? '').trim();
    final code = (target.isNotEmpty ? target : track.code)
        .toLowerCase()
        .split(RegExp(r'[-_]'))
        .first;
    if (code == 'ar' && arabic == null) arabic = track;
    if (code == 'en' && english == null) english = track;
  }
  final out = <SubtitleTrack>[
    if (arabic != null) arabic,
    if (english != null) english,
  ];
  if (out.isEmpty) return tracks.take(2).toList();
  return out;
}

/// كود اللغة الأساسي للتركة: العربي/الإنجليزي بيتقروا من [translateTo] لو
/// موجود، لأن التركة المترجمة لعربي كودها الأصلي حاجة تانية.
String subtitleBaseCode(SubtitleTrack track) {
  final target = (track.translateTo ?? '').trim();
  final code = (target.isNotEmpty ? target : track.code).toLowerCase();
  return code.split(RegExp(r'[-_]')).first;
}

/// ترتيب قايمة لغات الترجمة في كل الشاشات: العربي الأول، بعده الإنجليزي،
/// وبعدهم الباقي زي ما جه.
///
/// الترتيب مش أبجدي عن قصد: دول اللغتين اللي المستخدم بيختار من بينهم في
/// العادي، وأي قايمة تبدأ بغيرهم بتخلي الاختيار المعتاد مدفون تحت لغات
/// مش هيفتحها.
List<SubtitleTrack> orderedSubtitleTracks(List<SubtitleTrack> tracks) {
  final picked = pickerSubtitleTracks(tracks);
  final arabic = <SubtitleTrack>[];
  final english = <SubtitleTrack>[];
  final rest = <SubtitleTrack>[];
  for (final track in picked) {
    final code = subtitleBaseCode(track);
    if (code == 'ar') {
      arabic.add(track);
    } else if (code == 'en') {
      english.add(track);
    } else {
      rest.add(track);
    }
  }
  return <SubtitleTrack>[...arabic, ...english, ...rest];
}

/// اللغات اللي بتفضل ظاهرة قبل «المزيد»: العربي والإنجليزي وبس.
///
/// لو الفيديو مالوش ولا واحدة منهم، بنعرض أول لغتين زي الأول بدل قايمة
/// فاضية. العربي والإنجليزي عمرهم ما بيروحوا جوه المجموعة المخفية.
List<SubtitleTrack> basicSubtitleTracks(List<SubtitleTrack> tracks) {
  final ordered = orderedSubtitleTracks(tracks);
  final basic = <SubtitleTrack>[
    for (final track in ordered)
      if (subtitleBaseCode(track) == 'ar') track,
    for (final track in ordered)
      if (subtitleBaseCode(track) == 'en') track,
  ];
  if (basic.isEmpty) return ordered.take(2).toList();
  return basic;
}

/// باقي الترجمات اللي بتظهر بعد «إظهار باقي الترجمات».
List<SubtitleTrack> extraSubtitleTracks(List<SubtitleTrack> tracks) {
  final primary = primarySubtitleTracks(tracks).map((t) => t.id).toSet();
  return <SubtitleTrack>[
    for (final track in tracks)
      if (!primary.contains(track.id)) track,
  ];
}

/// تحريك الكيوات لمقطع مقصوص: المقطع بيبدأ من ٠، فالترجمة لازم تبدأ من ٠.
///
/// [start] بداية المقطع في الفيديو الأصلي، و[length] طول المقطع. أي كيو خارج
/// المقطع بيتشال، واللي على الحد بيتقص، واللي بيبدأ قبل البداية بيتقص عند ٠.
List<Cue> shiftCuesToClip(
  List<Cue> cues, {
  required int start,
  required int length,
}) {
  if (start <= 0 && length <= 0) return cues;
  final end = length > 0 ? start + length : null;
  final out = <Cue>[];
  for (final cue in cues) {
    final cueStart = cue.start.inMilliseconds / 1000.0;
    final cueEnd = cue.end.inMilliseconds / 1000.0;
    if (end != null && cueStart >= end) continue;
    final from = cueStart < start ? 0.0 : cueStart - start;
    final rawTo = cueEnd - start;
    final to = end == null ? rawTo : math.min(rawTo, (end - start).toDouble());
    if (to <= from) continue;
    out.add(
      Cue(
        start: Duration(milliseconds: (from * 1000).round()),
        end: Duration(milliseconds: (to * 1000).round()),
        text: cue.text,
      ),
    );
  }
  return out;
}

/// النسخة القديمة: هدف عربي واحد، والصف المترجم بييجي بعد التركة اللي
/// اتولد منها. سايبينها زي ما هي عشان اللي بيعتمد عليها مايتغيّرش، والشيت
/// بقى بيستخدم [withTranslations].
List<SubtitleTrack> withArabicTranslations(
  List<SubtitleTrack> tracks, {
  String language = 'ar',
}) {
  final out = <SubtitleTrack>[];
  final hasArabic = tracks.any(
    (track) => track.code.toLowerCase().startsWith(language),
  );
  for (final track in tracks) {
    out.add(track);
    if (hasArabic) continue;
    if (track.code.toLowerCase().startsWith(language)) continue;
    final translated = track.translatedTo(language);
    if (translated != null) out.add(translated);
  }
  return out;
}

/// أسماء اللغات اللي المحرك بيرجّعها إنجليزي («Arabic»، «German (Germany)»)،
/// والواجهة عربية، فبنكتب اسم اللغة بالعربي ونرجّع اسم المحرك لو اللغة مش
/// معروفة. المفتاح هو أول جزء من الكود: `ar`، `pt-BR`، `zh-Hans`.
const Map<String, String> _languageNames = <String, String>{
  'ar': 'العربية',
  'en': 'الإنجليزية',
  'de': 'الألمانية',
  'fr': 'الفرنسية',
  'es': 'الإسبانية',
  'pt': 'البرتغالية',
  'it': 'الإيطالية',
  'tr': 'التركية',
  'ru': 'الروسية',
  'uk': 'الأوكرانية',
  'nl': 'الهولندية',
  'pl': 'البولندية',
  'ro': 'الرومانية',
  'el': 'اليونانية',
  'cs': 'التشيكية',
  'hu': 'المجرية',
  'sv': 'السويدية',
  'da': 'الدنماركية',
  'fi': 'الفنلندية',
  'no': 'النرويجية',
  'he': 'العبرية',
  'fa': 'الفارسية',
  'ur': 'الأردية',
  'hi': 'الهندية',
  'bn': 'البنغالية',
  'ta': 'التاميلية',
  'ml': 'المالايالامية',
  'id': 'الإندونيسية',
  'ms': 'الماليزية',
  'vi': 'الفيتنامية',
  'th': 'التايلاندية',
  'ja': 'اليابانية',
  'ko': 'الكورية',
  'zh': 'الصينية',
  'sw': 'السواحيلية',
  'am': 'الأمهرية',
  'so': 'الصومالية',
  'ha': 'الهوسا',
};

String subtitleLanguageName(String code, String fallback) {
  final key = code.toLowerCase().split(RegExp(r'[-_]')).first;
  final known = _languageNames[key];
  if (known != null) return known;
  final cleaned = fallback.trim();
  return cleaned.isEmpty ? code : cleaned;
}

/// سطر ترجمة واحد بوقته.
class Cue {
  const Cue({required this.start, required this.end, required this.text});

  final Duration start;
  final Duration end;
  final String text;
}

/// قراءة WebVTT اللي المحرك بيرجّعه. بسيطة عن قصد: بتفهم التوقيتات والنص
/// ووسوم التنسيق، ومابتتعاملش مع الأنماط والمواضع.
List<Cue> parseVtt(String raw) {
  final cues = <Cue>[];
  final lines = const LineSplitter().convert(raw.replaceAll('\r\n', '\n'));
  var index = 0;
  while (index < lines.length) {
    final line = lines[index].trim();
    if (line.contains('-->')) {
      final parts = line.split('-->');
      final start = _time(parts.first.trim());
      final end = _time(parts.last.trim().split(' ').first);
      final text = <String>[];
      index++;
      while (index < lines.length && lines[index].trim().isNotEmpty) {
        text.add(_clean(lines[index]));
        index++;
      }
      if (start != null && end != null && text.isNotEmpty) {
        cues.add(Cue(start: start, end: end, text: text.join('\n')));
      }
      continue;
    }
    index++;
  }
  return cues;
}

/// تنظيف سطر ترجمة: كيانات HTML، ووسوم التنسيق، ووسوم توقيت الكلمة
/// (`<00:00:00.000>` و`<c>`)، وأقواس الأنماط.
///
/// ترجمة يوتيوب التلقائية بترجّع النص مليان بالحاجات دي، ولو سابناها
/// المشغّل بيقراها كنص عادي ويطلع كلام غريب على الشاشة.
String _clean(String line) {
  var text = line;
  // كيانات HTML: &amp; &lt; &#39; &#x27; ...
  text = text.replaceAllMapped(
    RegExp(r'&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);'),
    (match) => _entity(match.group(1) ?? ''),
  );
  // وسوم التوقيت والتنسيق: <00:00:00.000>، </c>، <c.colorE5E5E5>، <i>.
  text = text.replaceAll(RegExp(r'<[^>]*>'), '');
  // أقواس أنماط ASS/VTT: {\an8}.
  text = text.replaceAll(RegExp(r'\{[^}]*\}'), '');
  return text.replaceAll('\u00a0', ' ').trim();
}

String _entity(String name) {
  const named = <String, String>{
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
    'lrm': '',
    'rlm': '',
    'zwnj': '',
    'zwj': '',
  };
  final lower = name.toLowerCase();
  final known = named[lower];
  if (known != null) return known;
  if (lower.startsWith('#x')) {
    final code = int.tryParse(lower.substring(2), radix: 16);
    return code == null ? '' : String.fromCharCode(code);
  }
  if (lower.startsWith('#')) {
    final code = int.tryParse(lower.substring(1));
    return code == null ? '' : String.fromCharCode(code);
  }
  return '';
}

Duration? _time(String raw) {
  final match = RegExp(
    r'^(?:(\d+):)?(\d{1,2}):(\d{2})[.,](\d{1,3})$',
  ).firstMatch(raw);
  if (match == null) return null;
  final hours = int.tryParse(match.group(1) ?? '0') ?? 0;
  final minutes = int.parse(match.group(2)!);
  final seconds = int.parse(match.group(3)!);
  final millis = int.parse(match.group(4)!.padRight(3, '0'));
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    milliseconds: millis,
  );
}

/// الترجمة اللي جاية من المحرك مش دايماً WebVTT: الصيغة اللي بتيجي مع
/// الفيديو ممكن تكون json3، وممكن كمان SRT بفواصل عشريّة بفاصلة. الدالة دي
/// بتقرأ الشكلين، وأي شكل تاني بترجّع قايمة فاضية بدل ما ترمي.
List<Cue> parseCues(String raw) {
  final text = raw.trimLeft();
  if (text.startsWith('{')) return normalizeCues(parseJson3(text));
  return normalizeCues(parseVtt(text));
}

/// ترتيب وتنضيف التوقيتات.
///
/// ترجمة يوتيوب التلقائية فيها سطور بتتقاطع (سطر بيبدأ قبل ما اللي قبله
/// يخلص)، ودي بتلخبط أي مشغّل وبتخلي ترجمة الأفلام (mov_text) ترفض الملف.
/// فبنرتّب، وبنقصّ نهاية السطر اللي قبله عند بداية الجديد، وبنشيل التكرار.
List<Cue> normalizeCues(List<Cue> cues) {
  final sorted = <Cue>[...cues.where((cue) => cue.text.trim().isNotEmpty)];
  sorted.sort((a, b) => a.start.compareTo(b.start));
  final out = <Cue>[];
  for (final cue in sorted) {
    if (out.isEmpty) {
      out.add(cue);
      continue;
    }
    final previous = out.last;
    if (cue.text == previous.text && cue.start <= previous.end) {
      // نفس الكلام متكرر ومتقاطع: بنمدّ السطر الأول بدل ما نحط نسخة.
      out[out.length - 1] = Cue(
        start: previous.start,
        end: cue.end > previous.end ? cue.end : previous.end,
        text: previous.text,
      );
      continue;
    }
    if (cue.start < previous.end) {
      final trimmed = Cue(
        start: previous.start,
        end: cue.start,
        text: previous.text,
      );
      if (trimmed.end - trimmed.start >= const Duration(milliseconds: 120)) {
        out[out.length - 1] = trimmed;
      } else {
        out.removeLast();
      }
    }
    out.add(cue);
  }
  return out;
}

/// صيغة json3 من يوتيوب: كل حدث ليه `tStartMs` و`dDurationMs` وكلام في
/// `segs[].utf8`، وبيكون فيها أحداث فاضية وأحداث بتبدأ من نفس اللحظة.
List<Cue> parseJson3(String raw) {
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return const <Cue>[];
  }
  if (decoded is! Map) return const <Cue>[];
  final events = decoded['events'];
  if (events is! List) return const <Cue>[];
  final cues = <Cue>[];
  for (final event in events) {
    if (event is! Map) continue;
    final startMs = event['tStartMs'];
    if (startMs is! num) continue;
    final segs = event['segs'];
    final buffer = StringBuffer();
    if (segs is List) {
      for (final seg in segs) {
        if (seg is Map) buffer.write((seg['utf8'] ?? '').toString());
      }
    }
    final text = _clean(buffer.toString());
    if (text.isEmpty) continue;
    final durationMs = event['dDurationMs'] is num
        ? (event['dDurationMs'] as num).toInt()
        : 0;
    cues.add(
      Cue(
        start: Duration(milliseconds: startMs.toInt()),
        end: Duration(milliseconds: startMs.toInt() + durationMs),
        text: text,
      ),
    );
  }
  // يوتيوب بيبعت `dDurationMs` غايب أو صفر في كتير من أحداث json3، فيطلع
  // السطر بداية ونهاية واحدة (طول صفر). أي مشغّل بيدوّر على الموضع مش
  // بيعرض سطر طوله صفر، فالترجمة كانت بتتحمّل وتتحفظ ومافيش سطر بيبان.
  // بنمدّ النهاية لحد بداية السطر اللي بعده، وبحد أقصى ٣ ثواني.
  for (var i = 0; i < cues.length; i++) {
    final cue = cues[i];
    if (cue.end > cue.start) continue;
    final next = i + 1 < cues.length ? cues[i + 1].start : null;
    cues[i] = Cue(
      start: cue.start,
      end: next != null && next > cue.start
          ? next
          : cue.start + const Duration(seconds: 3),
      text: cue.text,
    );
  }
  return cues;
}

/// بتحوّل أي ترجمة اتقرت لملف WebVTT حقيقي، عشان اللي بيتحفظ جنب الفيديو
/// يكون vtt فعلًا مهما كانت صيغة اللي جاي من المحرك.
String cuesToVtt(List<Cue> cues) {
  final buffer = StringBuffer('WEBVTT\n\n');
  for (final cue in cues) {
    buffer
      ..write(_stamp(cue.start))
      ..write(' --> ')
      ..write(_stamp(cue.end))
      ..write('\n')
      ..write(cue.text)
      ..write('\n\n');
  }
  return buffer.toString();
}

/// نفس الترجمة بصيغة SRT: المشغّلات على أندرويد بتقرا `.srt` جنب الفيديو
/// تلقائيًا، وبتتجاهل `.vtt` في أغلب الأجهزة.
String cuesToSrt(List<Cue> cues) {
  final buffer = StringBuffer();
  var index = 1;
  for (final cue in collapseRollingDuplicates(cues)) {
    buffer
      ..write(index++)
      ..write('\n')
      ..write(_srtStamp(cue.start))
      ..write(' --> ')
      ..write(_srtStamp(cue.end))
      ..write('\n')
      ..write(cue.text)
      ..write('\n\n');
  }
  return buffer.toString();
}

/// بتشيل السطر اللي بيتكرر بين كيوين متتاليين في الترجمة المتدحرجة.
///
/// **المشكلة:** ترجمة يوتيوب العربية (ASR) بتتبعت متدحرجة: الكيو الجديد
/// بيبدأ بآخر سطر اللي قبله، فالسطر الواحد بيتكتب مرتين في كيوين ورا بعض،
/// والمشغّل بيعرضه مرتين فوق بعض (وميض + تكديس). عيّنة
/// `test/fixtures/ar_rolling.vtt` هي الحالة دي بالحرف.
///
/// **القاعدة المتعمّدة إنها ضيقة:** التشابه بيتشال بس لما الكيوين متلاصقين
/// زمنيًا (بداية الجديد عند نهاية القديم، بسماحية ٣٠٠ مللي) وآخر سطر/سطور
/// القديم هي نفسها أول سطر/سطور الجديد. الترجمة العادية فيها فجوة بين
/// الكيوين ومابتكررش سطر الحدود، فمابتتلمسش. ولو التشابه هو الكيو كله
/// بنسيب سطر واحد على الأقل عشان مايطلعش كيو فاضي.
List<Cue> collapseRollingDuplicates(List<Cue> cues) {
  if (cues.length < 2) return cues;
  const touch = Duration(milliseconds: 300);
  final out = <Cue>[];
  for (final cue in cues) {
    if (out.isEmpty) {
      out.add(cue);
      continue;
    }
    final previous = out.last;
    final contiguous = cue.start <= previous.end + touch;
    if (!contiguous) {
      out.add(cue);
      continue;
    }
    final previousLines = previous.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final lines = cue.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    var overlap = 0;
    final most = lines.length - 1;
    for (var k = most; k >= 1; k--) {
      if (k > previousLines.length) continue;
      final tail = previousLines.sublist(previousLines.length - k);
      final head = lines.sublist(0, k);
      var same = true;
      for (var i = 0; i < k; i++) {
        if (tail[i] != head[i]) {
          same = false;
          break;
        }
      }
      if (same) {
        overlap = k;
        break;
      }
    }
    if (overlap == 0) {
      out.add(cue);
      continue;
    }
    out.add(
      Cue(
        start: cue.start,
        end: cue.end,
        text: lines.sublist(overlap).join('\n'),
      ),
    );
  }
  return out;
}

String _srtStamp(Duration value) {
  String two(int n) => n.toString().padLeft(2, '0');
  String three(int n) => n.toString().padLeft(3, '0');
  return '${two(value.inHours)}:${two(value.inMinutes % 60)}:${two(value.inSeconds % 60)}'
      ',${three(value.inMilliseconds % 1000)}';
}

String _stamp(Duration value) {
  String two(int n) => n.toString().padLeft(2, '0');
  String three(int n) => n.toString().padLeft(3, '0');
  return '${two(value.inHours)}:${two(value.inMinutes % 60)}:${two(value.inSeconds % 60)}'
      '.${three(value.inMilliseconds % 1000)}';
}

/// النص اللي بيتعرض في اللحظة دي، أو null لو مفيش.
String? cueAt(List<Cue> cues, Duration position) {
  for (final cue in cues) {
    if (position >= cue.start && position <= cue.end) return cue.text;
  }
  return null;
}

/// قراءة قايمة ترجمات جاية من المحرك، من أي شكل (رد الفحص أو حدث تحديث).
///
/// بترجّع null لو الحقل مش موجود أصلًا (مش نفس حاجة قايمة فاضية): الفرق
/// مهم، لأن «مفيش حقل» معناه إن الحدث مش بيتكلم عن الترجمات، و«قايمة
/// فاضية» معناه إن الفيديو مفيهوش ترجمة.
List<SubtitleTrack>? subtitleTracksFromPayload(Object? raw) {
  if (raw is! List) return null;
  final tracks = <SubtitleTrack>[];
  for (final entry in raw) {
    if (entry is! Map) continue;
    final track = SubtitleTrack.fromMap(Map<String, dynamic>.from(entry));
    if (track.code.isEmpty) continue;
    tracks.add(track);
  }
  return tracks;
}

/// رابط الترجمة اللي بنطلبه: بيجبر صيغة `json3` لروابط يوتيوب، لأن دي
/// الصيغة اللي [parseCues] بتفهمها. أي رابط تاني بيرجع زي ما هو.
///
/// ليه: يوتيوب بيرجّع نفس الرابط بصيغ مختلفة (json3 / vtt / xml). لو رجّع
/// xml، [parseCues] مابتفهمهوش وترجع صفر سطور — والمستخدم يشوف «مفيش ترجمة».
String captionUrlForParser(String url) =>
    _captionUrlWithFmt(url, 'json3') ?? url.trim();

/// نفس الرابط بصيغة معيّنة، أو null لو الرابط مش بتاع ترجمة يوتيوب.
/// بنستبدل `fmt` في الـquery بدل ما نلزقه، عشان مايتكررش.
String? _captionUrlWithFmt(String url, String fmt) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  final isYouTube =
      host.endsWith('youtube.com') ||
      host.endsWith('googlevideo.com') ||
      host.endsWith('youtube-nocookie.com');
  final isTimedText = uri.path.contains('/api/timedtext');
  if (!isYouTube && !isTimedText) return null;
  final params = <String, String>{...uri.queryParameters, 'fmt': fmt};
  return uri.replace(queryParameters: params).toString();
}

/// الروابط اللي بنجرّبها لملف الترجمة بالترتيب: json3 الأول (أدق صيغة
/// عندنا)، وبعده vtt، وبعدها الرابط زي ما هو.
///
/// ليه: يوتيوب بيرد ٢٠٠ بجسم فاضي لصيغة معيّنة وبيشتغل على التانية،
/// وقياسنا على timedtext من غير توقيع رجّع ٢٠٠ / صفر بايت. من غير السلسلة
/// دي المستخدم بيشوف «الترجمة دي جت فاضية» وفيه ترجمة موجودة.
List<String> captionFetchUrls(String url) {
  final trimmed = url.trim();
  final out = <String>[];
  for (final candidate in <String?>[
    _captionUrlWithFmt(trimmed, 'json3'),
    _captionUrlWithFmt(trimmed, 'vtt'),
    trimmed,
  ]) {
    if (candidate == null || candidate.isEmpty) continue;
    if (out.contains(candidate)) continue;
    out.add(candidate);
  }
  return out;
}

/// جملة «مفيش ترجمة» المناسبة للحالة.
///
/// مصدر مش يوتيوب: مسار الترجمات عندنا يوتيوب بس (InnerTube)، والمحرك لو
/// مارجّعش تركات يبقى مفيش ترجمة متاحة للفيديو ده — مش «جرّب تاني».
String subtitleNoneText({
  required String source,
  required bool captionsChecked,
  required bool timedOut,
  required bool problem,
}) {
  final isYouTube = source.toLowerCase().contains('youtube');
  if (!isYouTube) return 'مفيش ترجمة متاحة للفيديو ده.';
  if (captionsChecked) return 'مفيش ترجمة في الفيديو ده.';
  if (timedOut || problem)
    return 'ماعرفتش أجيب ترجمة للفيديو ده دلوقتي. جرّب تاني بعد شوية.';
  // لسه بندوّر: مفيش رد نهائي، فمش بنقول «مفيش ترجمة» قبل ما نعرف.
  return 'بندوّر على ترجمة…';
}

/// جملة فشل جلب ملف الترجمة.
///
/// يوتيوب: الرد الفاضي من timedtext ليه معنى معروف، فالجملة بتقول إن يوتيوب
/// مارجّعش الملف. أي مصدر تاني: مساره مختلف ومابنفترضش إن الرد معناه حاجة
/// عن المصدر، فالجملة محايدة.
String subtitleFailureText({
  required bool isYouTube,
  required bool emptyReply,
}) {
  if (!isYouTube) return subtitleFetchFailedMessage;
  return emptyReply
      ? 'الترجمة دي جت فاضية. جرّب ترجمة تانية.'
      : 'يوتيوب مارجّعش الترجمة دي. جرّب ترجمة تانية.';
}

/// ملف الترجمة اللي جنب فيديو على الجهاز.
///
/// الأول المسار المحفوظ مع العنصر، وبعده أي `.vtt`/`.srt` اسمه زي اسم
/// الفيديو. من غير ده الملف بيتفتح من غير ترجمة حتى لو الترجمة محفوظة جنبه.
Future<String?> sidecarFileFor({
  required String videoPath,
  String? savedPath,
}) async {
  if (savedPath != null && savedPath.isNotEmpty) {
    if (!savedPath.contains('/')) return savedPath;
    if (await File(savedPath).exists()) return savedPath;
    // مسار نسبي من MediaStore («Movies/Safi/x.fr.srt»): الملف جنب الفيديو
    // بنفس اسمه. البحث بالاسم ده مش بلغة معروفة، فأي لغة تختارها بتتلاقى.
    final relativeName = savedPath.split('/').last;
    if (relativeName.isNotEmpty) {
      final beside = File('${File(videoPath).parent.path}/$relativeName');
      if (await beside.exists()) return beside.path;
    }
  }
  final video = File(videoPath);
  final base = video.path.split('/').last;
  final stem = base.contains('.')
      ? base.substring(0, base.lastIndexOf('.'))
      : base;
  final dir = video.parent;
  final wanted = <String>[];
  for (final ext in const <String>['vtt', 'srt']) {
    wanted.add('$stem.$ext');
    wanted.add('$stem.ar.$ext');
    wanted.add('$stem.en.$ext');
  }
  for (final name in wanted) {
    final candidate = File('${dir.path}/$name');
    if (await candidate.exists()) return candidate.path;
  }
  // مفيش لف على محتويات المجلد: `dir.list()` على مجلد صور/فيديو كبير بيقعد
  // ثواني على الـUI isolate، والنتيجة إن دوسة «فتح» بتبان كأنها مابتعملش
  // حاجة. الأسماء المحتملة معروفة، وبنجرّبها هي وبس.
  return null;
}

/// قراءة سطور ترجمة من ملف على الجهاز. null لو الملف مش موجود.
Future<List<Cue>?> readLocalCues(String path) async {
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    final text = await file.readAsString();
    final cues = parseCues(text);
    return cues;
  } catch (_) {
    return null;
  }
}

/// أسماء اللغات اللي تتعرض في الاختيار: اسم مفهوم، مش كود مركّب زي ar-en-GB.
const Map<String, String> subtitleLanguageNames = <String, String>{
  'ar': 'العربية',
  'en': 'English',
  'fr': 'Français',
  'es': 'Español',
  'de': 'Deutsch',
  'tr': 'Türkçe',
  'ru': 'Русский',
  'ur': 'اردو',
  'hi': 'हिन्दी',
  'id': 'Indonesia',
  'fa': 'فارسی',
};

/// التراكات اللي اختيار الترجمة بره المشغّل بيعرضها.
///
/// ده فلتر عرض بس: التراكات اللي مالهاش رابط فعلي مش بتتعرض (الدوس عليها
/// بيدي ملف فاضي)، ودردشة البث المباشر مش ترجمة، والنسخة المرفوعة بتغلب
/// التلقائية لنفس اللغة، والطلب المترجَم (tlang) مش بيتولّد من هنا أصلًا
/// عشان ما نضربش مسار الترجمة الآلية بطلبات 429.
///
/// [usableSubtitleTracks] بتفضل زي ما هي: المحرك بينزّل بالـ--sub-langs
/// ومحتاج اللغة حتى لو رابطها ناقص.
List<SubtitleTrack> pickerSubtitleTracks(List<SubtitleTrack> all) {
  // الترتيب: المرفوعة القابلة للعرض، بعدها التلقائية القابلة للعرض، وأخيرًا
  // اللي مالهاش رابط (المحرك بينزّلها بكود اللغة، فصفها لسه شغّال).
  //
  // **سبب الترتيب ده:** الفلتر كان `playable` بس، والتراكات اللي جاية من
  // المحرك مابيكونش معاها `baseUrl` — فكانت بتتشال كلها من القايمة، ويفضل
  // صف واحد (اللي جاي من InnerTube برابطه). الفيديو اللي عنده ١١ لغة كان
  // بيعرض لغة واحدة. «مش قابلة للعرض في المشغّل» مش معناها «مش قابلة
  // للتنزيل».
  final ordered = <SubtitleTrack>[
    ...all.where((track) => !track.auto && track.playable),
    ...all.where((track) => track.auto && track.playable),
    ...all.where((track) => !track.playable),
  ];
  final out = <SubtitleTrack>[];
  // المفتاح هو هوية التركة (كود + لغة الترجمة)، مش كود اللغة الأساسي:
  // التطبيع لـ`ar` مخصص لاسم الملف والتقرير، ومابيصحّش يوحّد تركتين
  // مختلفتين في صف واحد.
  final seen = <String>{};
  for (final track in ordered) {
    final code = track.code.toLowerCase();
    if (code.startsWith('live_chat')) continue;
    if (!seen.add(track.id)) continue;
    out.add(track);
  }
  return out;
}

/// أرقام قايمة الترجمات زي ما هي قبل أي فلتر وبعده، لسطر التقرير.
///
/// من غيرها التقرير بيقول «لغة واحدة» ومابيقولش مين شال العشرة: الفلتر ولا
/// الازدواج ولا الرد نفسه جه ناقص.
Map<String, String> subtitleListTrace(List<SubtitleTrack> all) {
  final shown = pickerSubtitleTracks(all);
  return <String, String>{
    'tracks': '${all.length}',
    'playable': '${all.where((track) => track.playable).length}',
    'shown': '${shown.length}',
    'dropped_live': '${all.where((track) => track.code.toLowerCase().startsWith('live_chat')).length}',
    'deduped': '${all.where((track) => !track.code.toLowerCase().startsWith('live_chat')).length - shown.length}',
  };
}

/// الاسم اللي بيتعرض للتركة: لغة مفهومة، و«تلقائية» لوحدها لو كانت asr.
String pickerTrackName(SubtitleTrack track) {
  final code = track.code.toLowerCase();
  final base = code.split(RegExp(r'[-_]')).first;
  final known = subtitleLanguageNames[base];
  var label = known ?? (track.name.trim().isEmpty ? base : track.name.trim());
  // الاسم اللي يوتيوب بيرجّعه ساعات بيكون الكود نفسه (ar-en-GB): بنستبدله
  // باسم اللغة، عشان المستخدم مايشوفش كود مركّب.
  if (label.contains('-') || label.toLowerCase() == code) {
    label = known ?? base;
  }
  return label;
}

/// الاسم لوحده من غير «تلقائية»: الواجهة بترسم الجزئين كعنصرين منفصلين،
/// فالاتجاه بيتحدد لكل واحد لوحده.
String pickerTrackLabel(SubtitleTrack track) {
  final label = pickerTrackName(track);
  return track.auto ? '$label · تلقائية' : label;
}

/// نص الترجمة كفقرات متصلة، من غير توقيتات ومن غير تكرار.
///
/// ده تحسين جودة المخرج بس: مفيش أي مكان في الواجهة بيشرحه أو بيسميه.
/// يوتيوب بيكرّر السطر في كل كيوة وهو بيتزحلق (rolling captions)، فالسطر
/// الواحد كان بيطلع عشر مرات في الملف. هنا السطر اللي بيكمّل اللي قبله
/// بيتحسب سطر واحد، والفقرات بتتقفل على علامة وقف أو لما تطول.
List<String> narrativeParagraphs(List<Cue> cues, {int maxChars = 420}) {
  final lines = <String>[];
  for (final cue in cues) {
    final text = cue.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) continue;
    if (lines.isEmpty) {
      lines.add(text);
      continue;
    }
    final previous = lines.last;
    // السطر المتكرر أو اللي بيبدأ بآخر سطر: ده نفس السطر بيتزحلق.
    if (text == previous || previous.endsWith(text)) continue;
    if (text.startsWith(previous)) {
      lines[lines.length - 1] = text;
      continue;
    }
    // السطر الجديد بيكمّل نفس الجملة: بيتلزق مكانه.
    if (!previous.contains(RegExp(r'[.!?؟…]\s*$'))) {
      lines[lines.length - 1] = '$previous $text';
      continue;
    }
    lines.add(text);
  }
  final paragraphs = <String>[];
  final buffer = StringBuffer();
  for (final line in lines) {
    if (buffer.isNotEmpty && buffer.length + line.length + 1 > maxChars) {
      paragraphs.add(buffer.toString());
      buffer.clear();
    }
    if (buffer.isNotEmpty) buffer.write(' ');
    buffer.write(line);
    // علامة وقف = آخر فقرة.
    if (RegExp(r'[.!?؟…]\s*$').hasMatch(line)) {
      paragraphs.add(buffer.toString());
      buffer.clear();
    }
  }
  if (buffer.isNotEmpty) paragraphs.add(buffer.toString());
  return paragraphs;
}
