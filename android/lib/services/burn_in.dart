import 'subtitles.dart';

/// سكربت الإظهار: بياخد الكيوات المترجمة ويرجّع ملف .ass جاهز.
///
/// الشكل متطابق مع المرجع اللي المستخدم بعته: النص في النص تحت، وأبيض،
/// وحواليه صندوق أسود شبه شفاف على قد الكلام بس.
///
/// الأرقام نسبة من ارتفاع الإطار مش بكسلات، عشان تفضل زي ما هي في
/// الأفقي والرأسي: libass بيحجم السكربت على ارتفاع الفيديو، فالهامش تحت
/// بيفضل نفس النسبة في الاتجاهين.
///   MarginV = 76 من 720 = 10.5% من الارتفاع.
///   Fontsize = 40 من 720 = 5.5% (حجم الكابشن في المرجع).
///   Outline = 8 = حشوة الصندوق حوالين الكلام.
///   BackColour/OutlineColour = &H66000000 = أسود بـ٦٠% تعتيم.
///   BorderStyle = 3 = صندوق على قد السطر، مش شريط بعرض الفيديو.
/// الصندوق في ASS مستطيل: الاستدارة اللي في المرجع مالهاش مقابل في الصيغة،
/// فأقرب شكل هو المستطيل بحشوة صغيرة.
String buildAssScript(List<Cue> cues, {String fontName = 'Noto Sans Arabic SemBd'}) {
  final buffer = StringBuffer()
    ..writeln('[Script Info]')
    ..writeln('ScriptType: v4.00+')
    ..writeln('PlayResX: 1280')
    ..writeln('PlayResY: 720')
    ..writeln('WrapStyle: 0')
    ..writeln('ScaledBorderAndShadow: yes')
    ..writeln()
    ..writeln('[V4+ Styles]')
    ..writeln(
      'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, '
      'OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, '
      'ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, '
      'Alignment, MarginL, MarginR, MarginV, Encoding',
    )
    ..writeln(
      'Style: Safi,$fontName,40,&H00FFFFFF,&H00FFFFFF,&H66000000,&H66000000,'
      '-1,0,0,0,100,100,0,0,3,8,0,2,60,60,76,1',
    )
    ..writeln()
    ..writeln('[Events]')
    ..writeln(
      'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, '
      'Effect, Text',
    );
  // RLM قبل كل سطر عربي: من غيره علامة آخر السطر والأرقام بتتنقل غلط.
  const rlm = '\u200F';
  for (final cue in cues) {
    final text = cue.text
        .replaceAll('\r', ' ')
        .replaceAll('\n', r'\N')
        .replaceAll('{', r'\{')
        .replaceAll('}', r'\}');
    if (text.trim().isEmpty) continue;
    buffer.writeln(
      'Dialogue: 0,${_assTime(cue.start)},${_assTime(cue.end)},Safi,,0,0,0,,$rlm$text',
    );
  }
  return buffer.toString();
}

/// H:MM:SS.cc زي ما صيغة ass بتطلب.
String _assTime(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  final centis = ((value.inMilliseconds.remainder(1000)) ~/ 10)
      .toString()
      .padLeft(2, '0');
  return '$hours:$minutes:$seconds.$centis';
}
