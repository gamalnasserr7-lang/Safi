import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';

/// مصدرين للترجمة: المحرك الأول، وبعده InnerTube للغات اللي المحرك
/// مارجّعش ليها حاجة — بشرط إن معانا رابط التركة.
void main() {
  group('mergeSubtitleSources', () {
    test('المحرك مالوش ترجمة وInnerTube عنده إنجليزي: الصف بيظهر', () {
      const innerTube = <SubtitleTrack>[
        SubtitleTrack(
          code: 'en',
          name: 'English',
          url: 'https://www.youtube.com/api/timedtext?v=x&lang=en',
        ),
      ];
      final merged = mergeSubtitleSources(const <SubtitleTrack>[], innerTube);
      expect(merged.length, 1);
      expect(merged.single.code, 'en');
      expect(merged.single.url, isNotNull);
    });

    test('الاتنين عندهم إنجليزي: صف واحد، وتركة المحرك هي اللي بتفضل', () {
      const engine = <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English (engine)', url: 'https://e/1'),
      ];
      const innerTube = <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English (innertube)', url: 'https://i/1'),
      ];
      final merged = mergeSubtitleSources(engine, innerTube);
      expect(merged.length, 1);
      expect(merged.single.name, 'English (engine)');
    });

    test('تركة من غير رابط مبتتضافش', () {
      const innerTube = <SubtitleTrack>[
        SubtitleTrack(code: 'de', name: 'Deutsch'),
        SubtitleTrack(code: 'fr', name: 'Français', url: '  '),
      ];
      expect(mergeSubtitleSources(const <SubtitleTrack>[], innerTube), isEmpty);
    });

    test('الترتيب: تركات المحرك زي ما هي وبعدها الجديدة', () {
      const engine = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://e/ar'),
        SubtitleTrack(code: 'en', name: 'English', url: 'https://e/en'),
      ];
      const innerTube = <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English', url: 'https://i/en'),
        SubtitleTrack(code: 'tr', name: 'Türkçe', url: 'https://i/tr'),
      ];
      final merged = mergeSubtitleSources(engine, innerTube);
      expect(merged.map((track) => track.code).toList(), <String>['ar', 'en', 'tr']);
    });

    test('نفس اللغة بلهجة مختلفة بتتحسب نفس اللغة', () {
      const engine = <SubtitleTrack>[
        SubtitleTrack(code: 'en-US', name: 'English (US)', url: 'https://e/us'),
      ];
      const innerTube = <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English', url: 'https://i/en'),
      ];
      expect(mergeSubtitleSources(engine, innerTube).length, 1);
    });
  });

  group('حدث ترجمات بعد ما الفيديو ظهر', () {
    MediaInfo mediaWith(List<SubtitleTrack> tracks) => MediaInfo(
          title: 'فيديو',
          uploader: 'قناة',
          source: 'youtube',
          durationSeconds: 60,
          subtitles: tracks,
          captionsChecked: false,
        );

    test('صف InnerTube الإنجليزي بيفضل لما المحرك يرد بعربي بس', () {
      const innerTube = SubtitleTrack(
        code: 'en',
        name: 'English',
        url: 'https://www.youtube.com/api/timedtext?v=x&lang=en',
      );
      final media = mediaWith(const <SubtitleTrack>[innerTube]);
      const event = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, url: 'https://e/ar'),
      ];
      final merged = mergeCaptionsEvent(media, event, checked: true);
      expect(merged.subtitles.map((track) => track.code).toList(), <String>['ar', 'en']);
      expect(merged.subtitles.last.url, innerTube.url);
      expect(merged.captionsChecked, isTrue);
    });

    test('لو المحرك رد بإنجليزي كمان: صف واحد وبتركة المحرك', () {
      const innerTube = SubtitleTrack(
        code: 'en',
        name: 'English (innertube)',
        url: 'https://www.youtube.com/api/timedtext?v=x&lang=en',
      );
      final media = mediaWith(const <SubtitleTrack>[innerTube]);
      const event = <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English (engine)', url: 'https://e/en'),
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, url: 'https://e/ar'),
      ];
      final merged = mergeCaptionsEvent(media, event, checked: true);
      final english = merged.subtitles.where((track) => track.code == 'en').toList();
      expect(english.length, 1);
      expect(english.single.name, 'English (engine)');
      expect(merged.subtitles.length, 2);
    });

    test('حدث فاضي من غير تأكيد مايضيّعش اللي موجود', () {
      const innerTube = SubtitleTrack(code: 'en', name: 'English', url: 'https://i/en');
      final media = mediaWith(const <SubtitleTrack>[innerTube]);
      final merged = mergeCaptionsEvent(media, const <SubtitleTrack>[], checked: false);
      expect(merged.subtitles.length, 1);
      expect(merged.captionsChecked, isFalse);
    });
  });
}
