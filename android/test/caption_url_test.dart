import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// رابط الترجمة اللي بنطلبه لازم يبقى بصيغة parseCues بتفهمها.
void main() {
  test('رابط يوتيوب بيتحوّل لـjson3', () {
    final out = captionUrlForParser(
      'https://www.youtube.com/api/timedtext?v=abc&lang=ar&fmt=vtt',
    );
    expect(out, contains('fmt=json3'));
    expect(out, isNot(contains('fmt=vtt')));
    expect(out, contains('lang=ar'));
    expect(out, contains('v=abc'));
  });

  test('رابط من غير fmt بياخد json3', () {
    final out = captionUrlForParser('https://www.youtube.com/api/timedtext?v=abc&lang=en');
    expect(out, contains('fmt=json3'));
  });

  test('رابط googlevideo بيتحوّل', () {
    final out = captionUrlForParser('https://rr3---sn-x.googlevideo.com/api/timedtext?lang=ar');
    expect(out, contains('fmt=json3'));
  });

  test('رابط مش يوتيوب بيفضل زي ما هو', () {
    const url = 'https://example.com/subs.srt?x=1';
    expect(captionUrlForParser(url), url);
  });

  test('نص فاضي بيفضل فاضي', () {
    expect(captionUrlForParser('  '), '');
  });

  test('الـjson3 الناتج بيتقرا بـparseCues', () {
    // نفس الشكل اللي يوتيوب بيرجّعه في json3.
    const body = '{"events":[{"tStartMs":0,"dDurationMs":1500,'
        '"segs":[{"utf8":"مرحبا"}]}]}';
    final cues = parseCues(body);
    expect(cues.length, 1);
    expect(cues.first.text, 'مرحبا');
  });
}
