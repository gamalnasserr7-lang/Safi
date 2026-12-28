import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// سطر json3 من غير مدة، وسلسلة صيغ ملف الترجمة.
void main() {
  group('json3 من غير dDurationMs', () {
    test('نهاية السطر بتمتد لبداية اللي بعده', () {
      const raw = '{"events":['
          '{"tStartMs":1000,"segs":[{"utf8":"أهلا"}]},'
          '{"tStartMs":3000,"segs":[{"utf8":"بيك"}]},'
          '{"tStartMs":6000,"dDurationMs":2000,"segs":[{"utf8":"جيم"}]}'
          ']}';
      final cues = parseCues(raw);
      expect(cues.length, 3);
      expect(cues[0].start, const Duration(milliseconds: 1000));
      expect(cues[0].end, const Duration(milliseconds: 3000));
      expect(cues[1].end, const Duration(milliseconds: 6000));
      expect(cues[2].end, const Duration(milliseconds: 8000));
    });

    test('آخر سطر من غير مدة بياخد ٣ ثواني', () {
      const raw = '{"events":[{"tStartMs":2000,"segs":[{"utf8":"آخر سطر"}]}]}';
      final cues = parseCues(raw);
      expect(cues.length, 1);
      expect(cues.single.end - cues.single.start, const Duration(seconds: 3));
    });

    test('المدة الحقيقية مبتتغيرش', () {
      const raw = '{"events":[{"tStartMs":0,"dDurationMs":1200,"segs":[{"utf8":"سطر"}]}]}';
      final cues = parseCues(raw);
      expect(cues.single.end, const Duration(milliseconds: 1200));
    });
  });

  group('captionFetchUrls', () {
    test('رابط يوتيوب: json3 ثم vtt ثم زي ما هو', () {
      const url = 'https://www.youtube.com/api/timedtext?v=abc&lang=ar&fmt=srv3';
      final urls = captionFetchUrls(url);
      expect(urls.length, 3);
      expect(urls[0], contains('fmt=json3'));
      expect(urls[0], isNot(contains('fmt=srv3')));
      expect(urls[1], contains('fmt=vtt'));
      expect(urls[2], url);
      expect('fmt='.allMatches(urls[0]).length, 1);
    });

    test('رابط مش يوتيوب بيتطلب زي ما هو مرة واحدة', () {
      const url = 'https://cdn.example.com/subs/ar.vtt';
      expect(captionFetchUrls(url), <String>[url]);
    });
  });
}
