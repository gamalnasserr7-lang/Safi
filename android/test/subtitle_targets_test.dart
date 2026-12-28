import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// قايمة اللغات: كل صف ظاهر لازم يكون قابل للتنزيل فعلًا.
void main() {
  group('withTranslations', () {
    test('تركة مش قابلة للترجمة: مفيش صف مترجم خالص', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true),
      ];
      expect(withTranslations(tracks).length, 1);
    });

    test('تركة قابلة للترجمة: صف لكل هدف مش موجود في الفيديو', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, translatable: true),
      ];
      final out = withTranslations(tracks, targets: <String>['ar', 'en', 'fr']);
      // العربية موجودة أصلًا، فبيتضاف إنجليزي وفرنسي بس.
      expect(out.length, 3);
      expect(out[0].code, 'ar');
      expect(out.map((track) => track.id), <String>['ar', 'ar>en', 'ar>fr']);
    });

    test('لغة الفيديو مش بتتكرر لو المحرك رجّعها أصلًا', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, translatable: true),
        SubtitleTrack(code: 'en', name: 'English', auto: true, translatable: true),
      ];
      final out = withTranslations(tracks, targets: <String>['ar', 'en', 'de']);
      expect(out.map((track) => track.id), <String>['ar', 'en', 'ar>de']);
    });

    test('المرفوعة بتتقدم على التلقائية كمصدر للترجمة', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, translatable: true),
        SubtitleTrack(code: 'ar', name: 'العربية', auto: false, translatable: true),
      ];
      final out = withTranslations(tracks, targets: <String>['en']);
      final english = out.last;
      expect(english.id, 'ar>en');
      expect(english.auto, isFalse);
    });

    test('مفيش تكرار لو الهدف اتحط مرتين', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, translatable: true),
      ];
      final out = withTranslations(tracks, targets: <String>['en', 'en', 'EN']);
      expect(out.where((track) => track.id == 'ar>en').length, 1);
    });

    test('قايمة فاضية بتفضل فاضية', () {
      expect(withTranslations(const <SubtitleTrack>[]), isEmpty);
    });

    test('النسخة القديمة لسه شغالة بنفس الهدف العربي', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English', auto: false, translatable: true),
      ];
      final out = withArabicTranslations(tracks);
      expect(out.map((track) => track.id), <String>['en', 'en>ar']);
    });

    test('الصف المترجم بيتنزّل بلغة الترجمة مش بلغة المصدر', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, translatable: true),
      ];
      final english = withTranslations(tracks, targets: <String>['en']).last;
      // نفس اللي subtitleOptions بيبعته للمحرك: لغة الترجمة.
      expect(english.translateTo, 'en');
      expect(english.code, 'ar');
    });
  });

  group('اسم الصف وسطره الصغير', () {
    test('تركة مترجمة: الاسم لغة الترجمة، والسطر بيقول منين', () {
      const source = SubtitleTrack(code: 'ar', name: 'Arabic (auto)', auto: true, translatable: true);
      final english = source.translatedTo('en')!;
      expect(english.title, 'الإنجليزية');
      expect(english.note, 'مترجمة من العربية');
    });

    test('تركة تلقائية مش مترجمة: الاسم لغتها والسطر «تلقائي»', () {
      const track = SubtitleTrack(code: 'ar', name: 'Arabic (auto)', auto: true);
      expect(track.title, 'العربية');
      expect(track.note, 'تلقائي');
    });

    test('تركة مرفوعة عادية: مفيش سطر صغير', () {
      const track = SubtitleTrack(code: 'en', name: 'English');
      expect(track.title, 'الإنجليزية');
      expect(track.note, isNull);
    });
  });
}
