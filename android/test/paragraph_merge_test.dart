import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/transcript.dart';

Cue cue(int startMs, int endMs, String text) => Cue(
      start: Duration(milliseconds: startMs),
      end: Duration(milliseconds: endMs),
      text: text,
    );

void main() {
  test('السطور المتلاصقة بتتدمج في فقرة واحدة', () {
    final paragraphs = paragraphsOf(<Cue>[
      cue(0, 2000, 'دي مش'),
      cue(2000, 4000, 'هتنتهي'),
      cue(4000, 6000, 'بالسهولة دي'),
    ]);
    expect(paragraphs.length, 1);
    expect(paragraphs.first, 'دي مش هتنتهي بالسهولة دي');
  });

  test('سكوت ثانيتين = فقرة جديدة', () {
    final paragraphs = paragraphsOf(<Cue>[
      cue(0, 2000, 'الجملة الأولى.'),
      cue(4000, 6000, 'الجملة التانية.'),
    ]);
    expect(paragraphs.length, 2);
  });

  test('سطر جديد جوه الكابشن بيتشال، مش بيقسّم الفقرة', () {
    final paragraphs = paragraphsOf(<Cue>[
      cue(0, 2000, 'النهارده\nبنتكلم'),
      cue(2000, 3000, 'عن حاجة مهمة'),
    ]);
    expect(paragraphs.length, 1);
    expect(paragraphs.first.contains('\n'), isFalse);
    expect(paragraphs.first, 'النهارده بنتكلم عن حاجة مهمة');
  });

  test('السقف: ٣ جمل بتقفل الفقرة', () {
    final paragraphs = paragraphsOf(<Cue>[
      cue(0, 1000, 'واحد.'),
      cue(1000, 2000, 'اتنين.'),
      cue(2000, 3000, 'تلاتة.'),
      cue(3000, 4000, 'أربعة.'),
    ]);
    expect(paragraphs.length, 2);
    expect(paragraphs.first, 'واحد. اتنين. تلاتة.');
  });

  test('السقف: ٦٠ كلمة بتقفل الفقرة حتى بلا نقط', () {
    final long = List<String>.filled(40, 'كلمة').join(' ');
    final paragraphs = paragraphsOf(<Cue>[
      cue(0, 1000, long),
      cue(1000, 2000, long),
      cue(2000, 3000, 'آخر سطر'),
    ]);
    expect(paragraphs.length, greaterThan(1));
    for (final paragraph in paragraphs) {
      expect(paragraph.split(' ').length, lessThanOrEqualTo(maxParagraphWords + 2));
    }
    expect(maxParagraphWords, 60);
  });

  test('فقرة فاضية مش بتتضاف', () {
    expect(paragraphsOf(<Cue>[cue(0, 1000, '   ')]), isEmpty);
  });
}
