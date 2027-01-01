import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';

Cue cue(int second, String text) => Cue(
      start: Duration(seconds: second),
      end: Duration(seconds: second + 1),
      text: text,
    );

void main() {
  test('السطر المتزحلق بيتحسب مرة واحدة', () {
    final out = narrativeParagraphs(<Cue>[
      cue(0, 'Hey everybody'),
      cue(1, 'Hey everybody welcome'),
      cue(2, 'Hey everybody welcome to this'),
      cue(3, 'Hey everybody welcome to this A1 English lesson.'),
      cue(4, 'Today we talk about coffee.'),
    ]);
    // السطر المتزحلق اتحسب مرة واحدة، والجملتين بقتوا فقرتين مقروءتين.
    expect(out.length, 2);
    expect(out.first, 'Hey everybody welcome to this A1 English lesson.');
    expect(out.last, 'Today we talk about coffee.');
  });

  test('الجملة المتقطعة بتتلزق في سطر واحد', () {
    final out = narrativeParagraphs(<Cue>[
      cue(0, 'You can use this video to'),
      cue(1, 'train your listening.'),
    ]);
    expect(out.single, 'You can use this video to train your listening.');
  });

  test('الفقرات بتتقفل على علامة وقف', () {
    final out = narrativeParagraphs(<Cue>[
      cue(0, 'أول جملة.'),
      cue(1, 'تاني جملة؟'),
    ]);
    expect(out.length, 2);
    expect(out.first, 'أول جملة.');
    expect(out.last, 'تاني جملة؟');
  });

  test('مفيش توقيتات ولا عناوين WEBVTT في النص', () {
    final out = narrativeParagraphs(<Cue>[cue(0, 'WEBVTT'), cue(1, 'نص عادي.')]);
    expect(out.join(' '), isNot(contains('-->')));
    expect(out.join(' '), isNot(contains('00:00')));
  });

  test('الفقرة الطويلة بتتقسم', () {
    final long = List<Cue>.generate(30, (i) => cue(i, 'كلمة رقم $i في حكاية طويلة.'));
    final out = narrativeParagraphs(long, maxChars: 120);
    expect(out.length, greaterThan(1));
    expect(out.every((p) => p.length <= 200), isTrue);
  });
}
