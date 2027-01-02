import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_options.dart';
import 'package:safi_app/services/subtitles.dart';

void main() {
  group('قراءة الحدود', () {
    test('mm:ss و hh:mm:ss وثواني لوحدها', () {
      expect(parseMmSs('1:20'), 80);
      expect(parseMmSs('1:02:05'), 3725);
      expect(parseMmSs('80'), 80);
      expect(parseMmSs('0:30'), 30);
    });

    test('مدخلات غلط بترجع null مش صفر', () {
      expect(parseMmSs(''), isNull);
      expect(parseMmSs('abc'), isNull);
      expect(parseMmSs('1:99'), isNull);
      expect(parseMmSs('1:2:3:4'), isNull);
    });
  });

  group('التحقق', () {
    test('نهاية قبل البداية مرفوضة بجملة عربية', () {
      expect(trimProblem('10', '5'), isNotNull);
    });
    test('بداية بعد آخر الفيديو مرفوضة', () {
      expect(trimProblem('500', '510', durationSeconds: 100), isNotNull);
    });
    test('حقل فاضي معناه الفيديو كله', () {
      expect(trimProblem('', ''), isNull);
    });
    test('مدى سليم بيعدي', () {
      expect(trimProblem('10', '20', durationSeconds: 100), isNull);
    });
  });

  test('الفلاجز بترجع لنفس الحدود (عشان تعيش مع العنصر)', () {
    final extras = trimOptions(80, 140);
    final parsed = parseTrimSection(extras);
    expect(parsed, isNotNull);
    expect(parsed!.start, 80);
    expect(parsed.end, 140);
  });

  test('عنصر بلا قص مابيرجعش حدود', () {
    expect(parseTrimSection(const <DownloadOption>[]), isNull);
  });

  group('تحريك الكيوات للمقطع', () {
    const cues = <Cue>[
      Cue(start: Duration(seconds: 5), end: Duration(seconds: 7), text: 'قبل'),
      Cue(start: Duration(seconds: 20), end: Duration(seconds: 22), text: 'جوّه'),
      Cue(start: Duration(seconds: 25), end: Duration(seconds: 27), text: 'على الآخر'),
      Cue(start: Duration(seconds: 60), end: Duration(seconds: 62), text: 'برّه'),
    ];

    test('المقطع 20..30: الكيوات جوّه بتتحرك لتبدأ من 0، والباقي بيتشال', () {
      final shifted = shiftCuesToClip(cues, start: 20, length: 10);
      // «قبل» خلص قبل بداية المقطع (7 < 20) فمش جزء منه، و«برّه» بعد
      // نهايته. اللي فاضل: جوّه (0..2) وعلى الآخر (5..7).
      expect(shifted.length, 2);
      expect(shifted.first.start, Duration.zero);
      expect(shifted.first.text, 'جوّه');
      expect(shifted[1].start, Duration(seconds: 5));
      expect(shifted[1].end, Duration(seconds: 7));
      expect(shifted.any((cue) => cue.text == 'برّه'), isFalse);
    });

    test('كيو بيبدأ قبل المقطع ويكمّل جوّاه بيتقص عند 0', () {
      const straddling = <Cue>[
        Cue(start: Duration(seconds: 15), end: Duration(seconds: 25), text: 'مقطع'),
      ];
      final shifted = shiftCuesToClip(straddling, start: 20, length: 10);
      expect(shifted.single.start, Duration.zero);
      expect(shifted.single.end, Duration(seconds: 5));
    });

    test('من غير قص: الكيوات زي ما هي', () {
      final same = shiftCuesToClip(cues, start: 0, length: 0);
      expect(same.length, cues.length);
    });
  });

  test('العنصر بيحفظ الحدود ويرجعها بعد إعادة التشغيل', () {
    final item = DownloadItem(
      id: 'a',
      title: 't',
      label: '720p',
      phase: DownloadPhase.queued,
      trimStart: 30,
      trimEnd: 90,
      trimByEngine: true,
    );
    final back = DownloadItem.fromJson(item.toJson());
    expect(back.trimStart, 30);
    expect(back.trimEnd, 90);
    expect(back.trimByEngine, isTrue);
    expect(back.hasTrim, isTrue);
  });
}
