import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/format_utils.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_options.dart';
import 'package:safi_app/services/subtitles.dart';

/// الفلاجز اللي المحرك بياخدها للترجمة: اللغة المطلوبة هي اللي المستخدم
/// شافها، والصيغة srt.
void main() {
  String? valueOf(List<DownloadOption> options, String key) {
    for (final option in options) {
      if (option.key == key) return option.value ?? '';
    }
    return null;
  }

  group('فلاجز الترجمة', () {
    test('تركة عادية: بنسأل عن لغتها هي', () {
      const track = SubtitleTrack(code: 'ar', name: 'العربية', auto: true);
      final options = subtitleOptions(track);
      expect(valueOf(options, '--sub-langs'), 'ar.*,ar');
      expect(valueOf(options, '--convert-subs'), 'srt');
      expect(valueOf(options, '--sub-format'), 'srt/best');
      expect(options.any((option) => option.key == '--write-subs'), isTrue);
      expect(options.any((option) => option.key == '--write-auto-subs'), isTrue);
    });

    test('تركة مترجمة: بنسأل عن لغة الترجمة مش لغة المصدر', () {
      const source = SubtitleTrack(
        code: 'ar',
        name: 'العربية',
        auto: true,
        translatable: true,
      );
      final english = source.translatedTo('en');
      expect(english, isNotNull);
      final options = subtitleOptions(english!);
      expect(valueOf(options, '--sub-langs'), 'en.*,en');
      // الكود الأصلي موجود في التركة، لكنه مش اللي بيتبعت للمحرك.
      expect(english.code, 'ar');
      expect(english.translateTo, 'en');
    });

    test('تركة مترجمة بلغة فاضية بترجع للغة نفسها', () {
      const track = SubtitleTrack(code: 'de', name: 'الألمانية', translateTo: '  ');
      expect(valueOf(subtitleOptions(track), '--sub-langs'), 'de.*,de');
    });

    test('اسم ملف الترجمة بيحمل لغة الترجمة وامتداد srt', () {
      expect(subtitleFileName('عنوان الفيديو', 'en'), endsWith('.en.srt'));
      expect(subtitleFileName('عنوان الفيديو', 'ar'), endsWith('.ar.srt'));
      expect(subtitleFileName('', 'en'), 'safi.en.srt');
    });
  });
}
