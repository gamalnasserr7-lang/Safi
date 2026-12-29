import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/quality_rows.dart';

FormatOption _row({
  required String id,
  required int height,
  String sub = 'MP4',
  bool hasAudio = false,
  int? size,
  String? formatId,
}) =>
    FormatOption(
      id: id,
      label: '${height}p',
      sub: sub,
      kind: FormatKind.video,
      height: height,
      sizeBytes: size,
      formatId: formatId,
      hasAudio: hasAudio,
    );

/// تاب الفيديو: أربع جودات معروفة بالكتير، جودة واحدة لكل ارتفاع.
void main() {
  test('عشرين صف بيتقلّوا لأربع: 1080/720/480/360', () {
    final rows = <FormatOption>[
      for (final height in <int>[2160, 1440, 1080, 720, 480, 360, 240, 144])
        _row(id: 'v$height-mp4', height: height),
      for (final height in <int>[2160, 1440, 1080, 720, 480, 360, 240, 144])
        _row(id: 'v$height-webm', height: height, sub: 'WEBM'),
    ];
    final shown = topVideoRows(rows);
    expect(shown.map((row) => row.height).toList(), <int>[1080, 720, 480, 360]);
    expect(shown.length, 4);
  });

  test('نفس الارتفاع مرتين: صف واحد، MP4 قبل WEBM', () {
    final shown = topVideoRows(<FormatOption>[
      _row(id: 'a', height: 720, sub: 'WEBM'),
      _row(id: 'b', height: 720, sub: 'MP4'),
    ]);
    expect(shown.length, 1);
    expect(shown.single.id, 'b');
    expect(containerOf(shown.single), 'MP4');
  });

  test('اللي فيه صوت بيكسب الصيغة: بيتشغّل على طول', () {
    final shown = topVideoRows(<FormatOption>[
      _row(id: 'video-only', height: 720, sub: 'WEBM'),
      _row(id: 'muxed', height: 720, hasAudio: true, sub: 'WEBM · صورة وصوت'),
    ]);
    expect(shown.single.id, 'muxed');
  });

  test('مفيش ولا جودة معروفة: أعلى الارتفاعات الموجودة، والتاب مش فاضي', () {
    final shown = topVideoRows(<FormatOption>[
      _row(id: 'h2160', height: 2160),
      _row(id: 'h1440', height: 1440),
      _row(id: 'h240', height: 240),
    ]);
    expect(shown.map((row) => row.height).toList(), <int>[2160, 1440, 240]);
  });

  test('أقل من أربع: اللي موجود بس', () {
    final shown = topVideoRows(<FormatOption>[
      _row(id: 'h720', height: 720),
      _row(id: 'h360', height: 360),
    ]);
    expect(shown.map((row) => row.height).toList(), <int>[720, 360]);
  });

  test('الصوت مابيدخلش تاب الفيديو، والنص بيتشال منه وصف الستريم', () {
    final shown = topVideoRows(<FormatOption>[
      const FormatOption(
        id: 'a1',
        label: 'صوت',
        sub: 'MP4',
        kind: FormatKind.audio,
        hasAudio: true,
      ),
      _row(id: 'v1', height: 480),
    ]);
    expect(shown.length, 1);
    expect(shown.single.kind, FormatKind.video);
    // نص الصف الصيغة بس: مفيش «صورة بس» ولا «صوت بس» على الشاشة.
    expect(shown.single.sub, 'MP4');
    expect(shown.single.sub, isNot(contains('بس')));
  });

  test('قايمة فاضية: مفيش صفوف', () {
    expect(topVideoRows(const <FormatOption>[]), isEmpty);
  });
}
