import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/watch_prepare.dart';

/// التجهيز للمشاهدة بيدمج مسارين بنفسه بدل ما يسأل المحرك.
///
/// السبب: المحرك كان بياخد ١٤٢ و٢٧٤ ثانية في تجهيز فيديو واحد. لو عندنا
/// رابط فيديو ورابط صوت من نفس الرد، الدمج بالموكسر ثواني.
void main() {
  FormatOption row({
    required String id,
    String? playUrl,
    String? formatId,
    bool hasAudio = false,
    int height = 720,
    FormatKind kind = FormatKind.video,
  }) =>
      FormatOption(
        id: id,
        label: '${height}p',
        sub: 'mp4',
        kind: kind,
        height: height,
        playUrl: playUrl,
        formatId: formatId,
        hasAudio: hasAudio,
      );

  test('صف فيديو + صف صوت بروابط: بنرجع الاتنين للموكسر', () {
    final formats = <FormatOption>[
      row(id: 'v', playUrl: 'https://v/1'),
      row(id: 'a', playUrl: 'https://a/1', kind: FormatKind.audio),
    ];
    final target = watchMergeTarget(formats.first, formats);
    expect(target, isNotNull);
    expect(target!.video, 'https://v/1');
    expect(target.audio, 'https://a/1');
  });

  test('صف جواه صوت: بيتشغّل زي ما هو، مفيش دمج', () {
    final formats = <FormatOption>[
      row(id: 'p', playUrl: 'https://v/p', hasAudio: true),
      row(id: 'a', playUrl: 'https://a/1', kind: FormatKind.audio),
    ];
    expect(watchMergeTarget(formats.first, formats), isNull);
  });

  test('مفيش صف صوت: مفيش دمج (المحرك هو اللي بيجهّز)', () {
    final formats = <FormatOption>[
      row(id: 'v', playUrl: 'https://v/1'),
      row(id: 'e', formatId: '137'),
    ];
    expect(watchMergeTarget(formats.first, formats), isNull);
  });

  test('صف المحرك بلا رابط: مفيش دمج', () {
    final formats = <FormatOption>[
      row(id: 'e', formatId: '137'),
      row(id: 'a', playUrl: 'https://a/1', kind: FormatKind.audio),
    ];
    expect(watchMergeTarget(formats.first, formats), isNull);
  });
}
