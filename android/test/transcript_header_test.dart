import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/transcript.dart';

const List<Cue> _ar = <Cue>[
  Cue(start: Duration.zero, end: Duration(seconds: 3), text: 'أول جملة.'),
  Cue(start: Duration(seconds: 4), end: Duration(seconds: 7), text: 'تاني جملة.'),
];

const List<Cue> _en = <Cue>[
  Cue(start: Duration.zero, end: Duration(seconds: 3), text: 'First line.'),
  Cue(start: Duration(seconds: 4), end: Duration(seconds: 7), text: 'Second line.'),
];

void main() {
  test('الترويسة فيها المنصة والمدة واللغة والتاريخ', () {
    final t = Transcript(
      title: 'فيديو تجربة',
      arabic: _ar,
      original: _en,
      originalLabel: 'إنجليزي',
      platform: 'يوتيوب',
      durationSeconds: 754,
      savedAt: DateTime(2026, 12, 30),
    );
    final text = t.fileText;
    expect(text.contains('المنصة: يوتيوب'), isTrue);
    expect(text.contains('المدة: 12:34'), isTrue);
    expect(text.contains('اللغة: إنجليزي - عربي'), isTrue);
    expect(text.contains('التاريخ: 2026-12-30'), isTrue);
    // العنوان قبل الترويسة، والقسمين بعدها.
    expect(text.indexOf('فيديو تجربة') < text.indexOf('المنصة:'), isTrue);
    expect(text.indexOf('الترجمة العربية') < text.indexOf('النص الأصلي'), isTrue);
  });

  test('الملف بيرجع لنفس الترويسة لما يتقري تاني', () {
    final t = Transcript(
      title: 'فيديو تجربة',
      arabic: _ar,
      original: _en,
      originalLabel: 'إنجليزي',
      platform: 'فيسبوك',
      durationSeconds: 754,
      savedAt: DateTime(2026, 12, 30),
    );
    final back = transcriptFromFileText(t.fileText);
    expect(back.title, 'فيديو تجربة');
    expect(back.platform, 'فيسبوك');
    expect(back.durationSeconds, 754);
    expect(back.originalLabel, 'إنجليزي');
    expect(back.translated, isTrue);
    expect(back.languagePair, 'إنجليزي - عربي');
    expect(back.arabicText.contains('أول جملة'), isTrue);
    expect(back.originalText.contains('First line'), isTrue);
    expect(back.savedAt, isNotNull);
  });

  test('نص بلغة واحدة: قسم واحد، ومفيش تكرار', () {
    final t = Transcript(
      title: 'فيديو عربي',
      original: _ar,
      originalLabel: 'عربي',
      translated: false,
      durationSeconds: 60,
    );
    final text = t.fileText;
    expect(text.contains('الترجمة العربية'), isFalse);
    expect(text.contains('النص الأصلي (عربي)'), isTrue);
    expect(text.contains('اللغة: عربي (أصلي)'), isTrue);

    final back = transcriptFromFileText(text);
    expect(back.translated, isFalse);
    expect(back.arabicBody, isNull);
    expect(back.originalText.contains('أول جملة'), isTrue);
  });

  test('العلامة RTL بتتحط بس على فقرة بتبدأ بحاجة مش عربية', () {
    expect(arabicSafe('جملة عربية'), 'جملة عربية');
    expect(arabicSafe('2026 سنة'), '\u200F2026 سنة');
    expect(arabicSafe('"اقتباس"'), '\u200F"اقتباس"');
    expect(arabicSafe('  '), '');
  });

  test('اسم المنصة من الرابط', () {
    expect(platformLabelFor('https://www.youtube.com/watch?v=x'), 'يوتيوب');
    expect(platformLabelFor('https://fb.watch/abc/'), 'فيسبوك');
    expect(platformLabelFor('https://vm.tiktok.com/x/'), 'تيك توك');
    expect(platformLabelFor(''), '');
  });

  test('الفقرات بتتلزق والجمل بتقف عند ٣', () {
    final cues = <Cue>[
      for (var i = 0; i < 6; i++)
        Cue(
          start: Duration(seconds: i * 3),
          end: Duration(seconds: i * 3 + 2),
          text: 'جملة $i.',
        ),
    ];
    final paragraphs = paragraphsOf(cues);
    expect(paragraphs.length, greaterThan(1));
    expect(paragraphs.first.split('.').where((s) => s.trim().isNotEmpty).length, 3);
  });
}
