import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/transcript.dart';

Cue _cue(int startMs, int endMs, String text) => Cue(
      start: Duration(milliseconds: startMs),
      end: Duration(milliseconds: endMs),
      text: text,
    );

void main() {
  test('السطور المتتابعة بتتلزق في فقرة واحدة', () {
    final cues = [
      _cue(0, 1000, 'أول سطر'),
      _cue(1000, 2000, 'تاني سطر'),
      _cue(2000, 3000, 'تالت سطر'),
    ];
    final paragraphs = paragraphsOf(cues);
    expect(paragraphs.length, 1);
    expect(paragraphs.first, 'أول سطر تاني سطر تالت سطر');
  });

  test('سكوت ثانيتين بيفتح فقرة جديدة', () {
    final cues = [
      _cue(0, 1000, 'سطر'),
      _cue(4000, 5000, 'بعد سكوت'),
    ];
    final paragraphs = paragraphsOf(cues);
    expect(paragraphs.length, 2);
    expect(paragraphs.last, 'بعد سكوت');
  });

  test('سطر فيه سطور جوّاه بيتحوّل مسافات، والمسافات المكررة بتتقفل', () {
    final paragraphs = paragraphsOf([_cue(0, 1000, 'كلمة\nتانية   ومسافة')]);
    expect(paragraphs.first, 'كلمة تانية ومسافة');
  });

  test('٣ جمل كاملة بيفتحوا فقرة جديدة', () {
    final cues = [
      _cue(0, 1000, 'واحدة.'),
      _cue(1000, 2000, 'اتنين.'),
      _cue(2000, 3000, 'تلاتة.'),
      _cue(3000, 4000, 'أربعة.'),
    ];
    final paragraphs = paragraphsOf(cues);
    expect(paragraphs.length, 2);
    expect(paragraphs.first, 'واحدة. اتنين. تلاتة.');
    expect(paragraphs.last, 'أربعة.');
  });

  test('الملف: قسمين منفصلين لما فيه ترجمة وأصل', () {
    final transcript = Transcript(
      title: 'درس المونتاج',
      arabic: [_cue(0, 1000, 'أهلاً بيكم.')],
      original: [_cue(0, 1000, 'Welcome.')],
      originalLabel: 'إنجليزي',
    );
    final text = transcript.fileText;
    final arabicAt = text.indexOf('الترجمة العربية');
    final originalAt = text.indexOf('النص الأصلي (إنجليزي)');
    expect(arabicAt, greaterThanOrEqualTo(0));
    expect(originalAt, greaterThan(arabicAt));
    expect(text.contains('أهلاً بيكم.'), isTrue);
    expect(text.contains('Welcome.'), isTrue);
  });

  test('من غير ترجمة: قسم واحد بس', () {
    final transcript = Transcript(
      title: 'درس',
      original: [_cue(0, 1000, 'Welcome.')],
      originalLabel: 'إنجليزي',
    );
    final text = transcript.fileText;
    expect(text.contains('الترجمة العربية'), isFalse);
    expect(text.contains('النص الأصلي (إنجليزي)'), isTrue);
    expect('Welcome.'.allMatches(text).length, 1);
  });

  test('اسم الملف بيتنضّف من الرموز اللي مش صالحة', () {
    expect(transcriptFileName('a/b:c*?"<>|d'), 'a b c d.txt');
    expect(transcriptFileName('   '), 'safi-transcript.txt');
  });

  test('اسم اللغة بالعربي', () {
    expect(languageLabelFor('en'), 'إنجليزي');
    expect(languageLabelFor('ar'), 'عربي');
  });

  test('القارئ بيقرا الملف: القسمين بيرجعوا تاني', () {
    final original = Transcript(
      title: 'درس المونتاج',
      arabic: [_cue(0, 1000, 'أهلاً بيكم.')],
      original: [_cue(0, 1000, 'Welcome.')],
      originalLabel: 'إنجليزي',
    );
    final parsed = transcriptFromFileText(original.fileText, title: 'درس المونتاج');
    expect(parsed.hasArabic, isTrue);
    expect(parsed.hasOriginal, isTrue);
    expect(parsed.arabicText.contains('أهلاً بيكم.'), isTrue);
    expect(parsed.originalText.contains('Welcome.'), isTrue);
    expect(parsed.originalLabel, 'إنجليزي');
  });

  test('القارئ على ملف بقسم واحد: قسم واحد بس', () {
    final single = Transcript(
      title: 'درس',
      original: [_cue(0, 1000, 'Welcome.')],
      originalLabel: 'إنجليزي',
    );
    final parsed = transcriptFromFileText(single.fileText);
    expect(parsed.hasArabic, isFalse);
    expect(parsed.hasOriginal, isTrue);
    expect(parsed.originalText.contains('Welcome.'), isTrue);
  });

  test('ملف فاضي أو نص عشوائي: مفيش أقسام', () {
    expect(transcriptFromFileText('').hasArabic, isFalse);
    expect(transcriptFromFileText('').hasOriginal, isFalse);
    expect(transcriptFromFileText('كلام عادي').hasArabic, isFalse);
  });
}
