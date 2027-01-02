import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// العينات اللي تحت مش مكتوبة بإيدي: دي أول أسطر من رد المحرك الحقيقي
/// على فيديو عنده ترجمة (dQw4w9WgXcQ) في كل صيغة بيرجّعها.
const _json3 = '{"wireMagic":"pb3","events":['
    '{"tStartMs":1360,"dDurationMs":1680,"segs":[{"utf8":"[♪♪♪]"}]},'
    '{"tStartMs":18640,"dDurationMs":3240,"segs":[{"utf8":"♪ We\'re no strangers to love ♪"}]},'
    '{"tStartMs":22640,"dDurationMs":4320,"segs":[{"utf8":"♪ You know the rules\\nand so do I ♪"}]},'
    '{"tStartMs":27040,"dDurationMs":4000,"segs":[{"utf8":"♪ A full commitment\'s\\nwhat I\'m thinking of ♪"}]}'
    ']}';

const _srt = '1\n'
    '00:00:01,360 --> 00:00:03,040\n'
    '[♪♪♪]\n\n'
    '2\n'
    '00:00:18,640 --> 00:00:21,880\n'
    '♪ We\'re no strangers to love ♪\n';

const _vtt = 'WEBVTT\n'
    'Kind: captions\n'
    'Language: en\n\n'
    '00:00:01.360 --> 00:00:03.040\n'
    '[♪♪♪]\n\n'
    '00:00:18.640 --> 00:00:21.880\n'
    '♪ We\'re no strangers to love ♪\n';

/// الصيغة اللي المحرك بيرجّعها للـvtt في التلقائي: قايمة تشغيل HLS، مش ملف
/// ترجمة. تحميلها بيرجّع الأسطر دي بالحرف.
const _playlist = '#EXTM3U\n'
    '#EXT-X-VERSION:3\n'
    '#EXT-X-PLAYLIST-TYPE:VOD\n'
    '#EXT-X-TARGETDURATION:600\n'
    '#EXTINF:213,\n'
    'https://www.youtube.com/api/timedtext?caps=asr&v=dQw4w9WgXcQ&lang=en&fmt=vtt&range=0-213\n';

void main() {
  test('json3 الحقيقي بيتقرأ بتوقيتاته ونصه', () {
    final cues = parseCues(_json3);
    expect(cues, hasLength(4));
    expect(cues.first.start, const Duration(milliseconds: 1360));
    expect(cues.first.end, const Duration(milliseconds: 3040));
    expect(cues.first.text, '[♪♪♪]');
    expect(cues[1].text, '♪ We\'re no strangers to love ♪');
    expect(cues[2].text, contains('\n'));
  });

  test('srt الحقيقي بيتقرأ مع الفاصلة العشرية', () {
    final cues = parseCues(_srt);
    expect(cues, hasLength(2));
    expect(cues.first.start, const Duration(milliseconds: 1360));
    expect(cues.last.start, const Duration(seconds: 18, milliseconds: 640));
  });

  test('vtt الحقيقي بيتقرأ', () {
    final cues = parseCues(_vtt);
    expect(cues, hasLength(2));
    expect(cues.last.text, '♪ We\'re no strangers to love ♪');
  });

  test('قايمة تشغيل HLS مابتطلعش سطور وهمية', () {
    expect(parseCues(_playlist), isEmpty);
  });

  test('الملف اللي بيتحفظ جنب الفيديو vtt حقيقي مهما كانت صيغة المصدر', () {
    for (final source in [_json3, _srt, _vtt]) {
      final converted = cuesToVtt(parseCues(source));
      expect(converted.startsWith('WEBVTT\n\n'), isTrue);
      expect(converted, contains('00:00:01.360 --> 00:00:03.040'));
      expect(converted, contains('[♪♪♪]'));
      expect(converted, isNot(contains('"')));
      final again = parseCues(converted);
      expect(again, hasLength(parseCues(source).length));
    }
  });

  test('رد فاضي أو مش مفهوم مابيرميش', () {
    expect(parseCues(''), isEmpty);
    expect(parseCues('{"wireMagic":"pb3"}'), isEmpty);
    expect(parseCues('<tt><body/></tt>'), isEmpty);
    expect(parseCues('{مش json'), isEmpty);
  });

  test('اسم اللغة بيتكتب بالعربي واسم المحرك بيرجع للغات الغريبة', () {
    expect(subtitleLanguageName('ar', 'Arabic'), 'العربية');
    expect(subtitleLanguageName('pt-BR', 'Portuguese (Brazil)'), 'البرتغالية');
    expect(subtitleLanguageName('zh-Hans', 'Chinese (Simplified)'), 'الصينية');
    expect(subtitleLanguageName('xx', 'Klingon'), 'Klingon');
    expect(subtitleLanguageName('xx', ''), 'xx');
    const track = SubtitleTrack(code: 'ar', name: 'Arabic', auto: true);
    expect(track.label, 'العربية · تلقائي');
    const manual = SubtitleTrack(code: 'de-DE', name: 'German (Germany)');
    expect(manual.label, 'الألمانية');
  });
}
