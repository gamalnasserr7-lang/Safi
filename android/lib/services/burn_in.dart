import 'subtitles.dart';

/// سكربت الإظهار: بياخد الكيوات المترجمة ويرجّع ملف .ass جاهز.
///
/// الأرقام هنا مش زوق: ١٢٨٠×٧٢٠ هي نسبة الفيديو الأفقي، Alignment=2 يعني
/// تحت في النص، وBorderStyle=3 + Outline=6 بيعملوا شريط خلف النص عشان
/// يبان على أي خلفية فاتحة أو غامقة.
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
      'Style: Safi,$fontName,46,&H00FFFFFF,&H00FFFFFF,&H90000000,&H90000000,'
      '-1,0,0,0,100,100,0,0,3,6,0,2,60,60,26,1',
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
