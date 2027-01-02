import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';

void main() {
  group('تنضيف ترجمة يوتيوب التلقائية', () {
    test('كيانات HTML بتتفك ووسوم التوقيت بتتشال', () {
      const raw = '''WEBVTT

00:00:01.000 --> 00:00:03.500
<00:00:01.000><c>Tom &amp; Jerry</c> &lt;3 &#39;ok&#39;

00:00:03.500 --> 00:00:05.000
a &gt; b
''';
      final cues = parseVtt(raw);
      expect(cues.length, 2);
      expect(cues.first.text, "Tom & Jerry <3 'ok'");
      expect(cues.last.text, 'a > b');
    });

    test('السطور المتقاطعة بتتقص ومفيش تراكب', () {
      final cues = normalizeCues(const <Cue>[
        Cue(start: Duration(seconds: 1), end: Duration(seconds: 4), text: 'واحد'),
        Cue(start: Duration(seconds: 2), end: Duration(seconds: 5), text: 'اتنين'),
        Cue(start: Duration(seconds: 5), end: Duration(seconds: 7), text: 'تلاتة'),
      ]);
      expect(cues.length, 3);
      expect(cues[0].end, const Duration(seconds: 2));
      for (var i = 1; i < cues.length; i++) {
        expect(cues[i].start >= cues[i - 1].end, isTrue);
      }
    });

    test('نفس الكلام المتكرر بيتدمج مش بيتكرر', () {
      final cues = normalizeCues(const <Cue>[
        Cue(start: Duration(seconds: 1), end: Duration(seconds: 2), text: 'أهلا'),
        Cue(start: Duration(seconds: 2), end: Duration(seconds: 3), text: 'أهلا'),
      ]);
      expect(cues.length, 1);
      expect(cues.single.end, const Duration(seconds: 3));
    });

    test('srt بيتكتب بالشكل اللي المشغّلات بتقراه', () {
      final srt = cuesToSrt(const <Cue>[
        Cue(start: Duration(minutes: 1, seconds: 2, milliseconds: 500), end: Duration(minutes: 1, seconds: 4), text: 'كلام'),
      ]);
      expect(srt.contains('1\n00:01:02,500 --> 00:01:04,000\nكلام'), isTrue);
    });
  });


  group('الترجمة للعربية', () {
    test('لغة قابلة للترجمة بتظهر مرتين: زي ما هي ومترجمة', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English', url: 'https://x/1', translatable: true),
        SubtitleTrack(code: 'de', name: 'Deutsch', url: 'https://x/2'),
      ];
      final shown = withArabicTranslations(tracks);
      expect(shown.length, 3);
      expect(shown[1].label, 'العربية (مترجمة)');
      expect(shown[1].translateTo, 'ar');
      expect(shown[1].urlFor(fmt: 'vtt'), contains('tlang=ar'));
      // الألمانية مش قابلة للترجمة: مفيش نسخة زيادة.
      expect(shown.where((track) => track.translateTo == 'ar').length, 1);
    });

    test('فيديو عنده عربي أصلاً: مفيش نسخة مترجمة', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://x/ar'),
        SubtitleTrack(code: 'en', name: 'English', url: 'https://x/1', translatable: true),
      ];
      final shown = withArabicTranslations(tracks);
      expect(shown.length, 2);
      expect(shown.any((track) => track.translateTo == 'ar'), isFalse);
    });

    test('نفس اللغة أصلية ومترجمة ليهم مفتاحين مختلفين', () {
      const original = SubtitleTrack(code: 'en', name: 'English', url: 'https://x/1', translatable: true);
      final translated = original.translatedTo('ar')!;
      expect(original.id, 'en');
      expect(translated.id, 'en>ar');
    });
  });

  group('رابط الترجمة', () {
    test('fmt بيتحط صريح، والرابط بيتقفل بـUri.replace', () {
      const track = SubtitleTrack(
        code: 'en',
        name: 'English',
        url: 'https://www.youtube.com/api/timedtext?v=abc&lang=en&exp=123',
        translatable: true,
      );
      final url = track.urlFor(fmt: 'vtt')!;
      expect(url, contains('fmt=vtt'));
      // التوقيع اللي كان في الرابط لازم يفضل زي ما هو.
      expect(url, contains('exp=123'));
      expect(url, contains('v=abc'));
    });

    test('tlang بيتبعت بس للغة قابلة للترجمة', () {
      const ok = SubtitleTrack(
        code: 'en',
        name: 'English',
        url: 'https://www.youtube.com/api/timedtext?v=abc&lang=en',
        translatable: true,
      );
      expect(ok.urlFor(fmt: 'vtt', language: 'ar'), contains('tlang=ar'));
      const no = SubtitleTrack(
        code: 'en',
        name: 'English',
        url: 'https://www.youtube.com/api/timedtext?v=abc&lang=en',
      );
      expect(no.urlFor(fmt: 'vtt', language: 'ar'), isNull);
      expect(no.translatedTo('ar'), isNull);
    });

    test('اللغة المترجمة بتاخد اسم واضح', () {
      const track = SubtitleTrack(
        code: 'en',
        name: 'English',
        url: 'https://x/y',
        translatable: true,
        translateTo: 'ar',
      );
      expect(track.label, 'العربية (مترجمة)');
    });
  });
}
