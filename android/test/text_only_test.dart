import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/text_only.dart';

List<Cue> cues(List<(int, int, String)> raw) => raw
    .map((e) => Cue(start: Duration(seconds: e.$1), end: Duration(seconds: e.$2), text: e.$3))
    .toList();

void main() {
  final arabic = cues(<(int, int, String)>[
    (0, 3, 'بسم الله نبدأ'),
    (3, 6, 'النهارده بنتكلم عن حاجة مهمة'),
  ]);
  final original = cues(<(int, int, String)>[
    (0, 3, 'Welcome back'),
    (3, 6, 'Today we talk about something important'),
  ]);

  group('جسم النص', () {
    test('بلا توقيت: فقرات', () {
      final body = textOnlyBody(arabic);
      expect(body, contains('بسم الله نبدأ'));
      expect(body.contains('['), isFalse);
    });

    test('بالتوقيت: سطر لكل جملة بتوقيت لاتيني', () {
      final body = textOnlyBody(arabic, includeTimestamps: true);
      expect(body.split('\n').length, 2);
      expect(body.startsWith('[00:00] بسم الله نبدأ'), isTrue);
      expect(body.contains('[00:03]'), isTrue);
    });

    test('توقيت فوق الساعة', () {
      expect(cueStamp(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
      expect(cueStamp(const Duration(seconds: 7)), '00:07');
      expect(cueStamp(const Duration(seconds: -5)), '00:00');
    });

    test('فاضي = فاضي، مش سطور فاضية', () {
      expect(textOnlyBody(const <Cue>[]), '');
      expect(
        textOnlyBody(cues(<(int, int, String)>[(0, 1, '   ')])),
        '',
      );
    });
  });

  group('الملف كامل', () {
    String build(TextOutput output, {bool stamps = false}) => buildTextOnlyText(
          title: 'فيديو تجربة',
          arabic: arabic,
          original: original,
          originalLabel: 'إنجليزي',
          output: output,
          includeTimestamps: stamps,
          platform: 'يوتيوب',
          durationSeconds: 3725,
          savedAt: DateTime(2026, 12, 30),
        );

    test('العربي فقط: قسم واحد ومفيش إنجليزي', () {
      final text = build(TextOutput.arabic);
      expect(text, contains('الترجمة العربية'));
      expect(text.contains('Welcome back'), isFalse);
      expect(text, contains('فيديو تجربة'));
      expect(text, contains('المدة: 62:05'));
      expect(text, contains('2026-12-30'));
    });

    test('الأصلي فقط', () {
      final text = build(TextOutput.original);
      expect(text, contains('النص الأصلي (إنجليزي)'));
      expect(text.contains('بسم الله نبدأ'), isFalse);
    });

    test('الاتنين: العربي الأول وبعده الأصلي بفاصل', () {
      final text = build(TextOutput.both);
      final arabicAt = text.indexOf('الترجمة العربية');
      final originalAt = text.indexOf('النص الأصلي (إنجليزي)');
      expect(arabicAt, greaterThan(0));
      expect(originalAt, greaterThan(arabicAt));
    });

    test('التوقيت بيدخل في الملف', () {
      final text = build(TextOutput.both, stamps: true);
      expect(text, contains('[00:00] بسم الله نبدأ'));
      expect(text, contains('[00:00] Welcome back'));
      expect(text, contains('[00:03] Today we talk'));
    });

    test('مفيش نص خالص = ملف فاضي (مفيش ملف يتكتب)', () {
      final text = buildTextOnlyText(
        title: 'x',
        arabic: const <Cue>[],
        original: const <Cue>[],
        originalLabel: '',
        output: TextOutput.both,
      );
      expect(text, '');
    });

    test('الوجهة المختارة بتحدد الأقسام: العربي فقط مش بيتكتب لو مفيش ترجمة', () {
      final text = buildTextOnlyText(
        title: 'x',
        arabic: const <Cue>[],
        original: original,
        originalLabel: 'إنجليزي',
        output: TextOutput.arabic,
      );
      expect(text, '');
    });
  });

  group('الاسم والوسوم', () {
    test('اسم الملف من P5', () {
      expect(textOnlyFileName('اسم/فيديو: تجربة'), endsWith('.txt'));
      expect(textOnlyFileName('اسم/فيديو: تجربة').contains('/'), isFalse);
      expect(textOnlyFileName(''), 'safi-transcript.txt');
    });

    test('الحجم بالكيلوبايت', () {
      expect(textOnlySizeLabel(0), '-');
      expect(textOnlySizeLabel(900), '900 بايت');
      expect(textOnlySizeLabel(2048), '2.0 كيلوبايت');
      expect(textOnlySizeLabel(20480), '20 كيلوبايت');
    });

    test('وسم اللغة', () {
      expect(textOnlyLanguageTag(output: TextOutput.arabic, originalLabel: 'إنجليزي'), 'عربي');
      expect(textOnlyLanguageTag(output: TextOutput.original, originalLabel: 'إنجليزي'), 'إنجليزي');
      expect(textOnlyLanguageTag(output: TextOutput.both, originalLabel: 'إنجليزي'), 'عربي + إنجليزي');
      expect(textOnlyLanguageTag(output: TextOutput.both, originalLabel: ''), 'عربي + أصلي');
    });
  });

  group('رسالة «مفيش نص» حسب المصدر', () {
    test('يوتيوب: مفيش ترجمة على الفيديو', () {
      expect(noTextMessageFor('https://www.youtube.com/watch?v=abc'), noCaptionsMessage);
      expect(noTextMessageFor('https://youtu.be/abc'), noCaptionsMessage);
      expect(noTextMessageFor('https://m.youtube.com/watch?v=abc'), noCaptionsMessage);
    });

    test('فيسبوك وتيك توك: الاستخراج ليوتيوب بس', () {
      expect(noTextMessageFor('https://www.facebook.com/watch/?v=1'), noCaptionEngineMessage);
      expect(noTextMessageFor('https://fb.watch/abc/'), noCaptionEngineMessage);
      expect(noTextMessageFor('https://www.tiktok.com/@x/video/1'), noCaptionEngineMessage);
      expect(noCaptionEngineMessage.contains('يوتيوب'), isTrue);
    });

    test('مفيش رابط: مفيش محرك', () {
      expect(hasCaptionEngine(''), isFalse);
      expect(noTextMessageFor(''), noCaptionEngineMessage);
    });

    test('الرسالتين مختلفتين، فمش هيتقروا كأنهم عيب واحد', () {
      expect(noCaptionsMessage == noCaptionEngineMessage, isFalse);
    });
  });

  group('إعدادات تاب النص', () {
    test('الافتراضي: الاتنين، بلا توقيت، المجلد الافتراضي', () {
      const settings = TextOnlySettings();
      expect(settings.output, TextOutput.both);
      expect(settings.includeTimestamps, isFalse);
      expect(settings.folder, defaultTextFolder);
      expect(settings.isDefaultFolder, isTrue);
    });

    test('الحفظ والقراءة', () {
      final saved = const TextOnlySettings().copyWith(
        output: TextOutput.arabic,
        includeTimestamps: true,
        folder: 'content://saf/ترجمات',
      );
      final back = TextOnlySettings.fromJson(saved.toJson());
      expect(back.output, TextOutput.arabic);
      expect(back.includeTimestamps, isTrue);
      expect(back.folder, 'content://saf/ترجمات');
      expect(back.isDefaultFolder, isFalse);
    });

    test('قيمة غريبة = الافتراضي', () {
      final back = TextOnlySettings.fromJson(<String, dynamic>{
        'output': 'nonsense',
        'folder': '   ',
      });
      expect(back.output, TextOutput.both);
      expect(back.folder, defaultTextFolder);
    });
  });
}
