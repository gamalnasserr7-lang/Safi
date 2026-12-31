import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/text_only.dart';

Cue cue(int from, int to, String text) => Cue(
      start: Duration(seconds: from),
      end: Duration(seconds: to),
      text: text,
    );

void main() {
  final cues = <Cue>[
    cue(0, 3, 'قبل المدى'),
    cue(4, 8, 'جوّه المدى'),
    cue(9, 14, 'على الحد'),
    cue(20, 25, 'بعد المدى'),
  ];

  test('من غير مدى: الكيوات زي ما هي', () {
    expect(clipCues(cues).length, 4);
  });

  test('المدى بيشيل اللي بره ويربّط اللي على الحد', () {
    final out = clipCues(cues, start: 5, end: 12);
    expect(out.map((c) => c.text).toList(), <String>['جوّه المدى', 'على الحد']);
    // «جوّه المدى» كان ٤–٨، فبيبدأ عند ٥ ويخلص ٨.
    expect(out.first.start.inSeconds, 0);
    expect(out.first.end.inSeconds, 3);
    // «على الحد» كان ٩–١٤، فبيخلص عند ١٢.
    expect(out.last.start.inSeconds, 4);
    expect(out.last.end.inSeconds, 7);
  });

  test('الناتج بيبدأ من صفر مهما كان بداية المدى', () {
    final out = clipCues(cues, start: 20, end: 25);
    expect(out.length, 1);
    expect(out.first.start.inSeconds, 0);
    expect(out.first.end.inSeconds, 5);
  });

  test('مدى مقلوب أو فاضي بيرجّع قايمة فاضية', () {
    expect(clipCues(cues, start: 10, end: 10), isEmpty);
    expect(clipCues(cues, start: 12, end: 5), isEmpty);
  });

  test('الإعدادات بتحفظ المدى وترجعه', () {
    const settings = TextOnlySettings(rangeStart: 60, rangeEnd: 120);
    expect(settings.hasRange, isTrue);
    final back = TextOnlySettings.fromJson(settings.toJson());
    expect(back.rangeStart, 60);
    expect(back.rangeEnd, 120);
    expect(const TextOnlySettings().hasRange, isFalse);
  });
}
