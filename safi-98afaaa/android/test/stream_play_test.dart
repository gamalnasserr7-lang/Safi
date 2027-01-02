import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/watch_prepare.dart';

/// المشاهدة الأساسية: ستريم مباشر من غير تنزيل.
void main() {
  FormatOption video(String id, {bool audio = false, String? url, int height = 720}) => FormatOption(
        id: id,
        label: '${height}p',
        sub: 'MP4',
        kind: FormatKind.video,
        height: height,
        formatId: id,
        hasAudio: audio,
        playUrl: url,
      );

  test('جودة فيها صوت ومعاها رابط: هي اللي تتشغّل على طول', () {
    final formats = <FormatOption>[
      video('137', url: 'https://x/v', height: 1080),
      video('22', audio: true, url: 'https://x/a', height: 720),
    ];
    final picked = streamSourceFor(formats);
    expect(picked, isNotNull);
    expect(picked!.formatId, '22');
    expect(picked.playUrl, 'https://x/a');
  });

  test('جودة من غير صوت مش ستريم حتى لو معاها رابط', () {
    final formats = <FormatOption>[video('137', url: 'https://x/v', height: 1080)];
    expect(streamSourceFor(formats), isNull);
  });

  test('رابط فاضي أو مسافات مش ستريم', () {
    final formats = <FormatOption>[
      video('22', audio: true, url: ''),
      video('18', audio: true, url: '   '),
    ];
    expect(streamSourceFor(formats), isNull);
  });

  test('صوت بس مش ستريم فيديو', () {
    const audio = FormatOption(
      id: '140',
      label: 'صوت',
      sub: 'M4A',
      kind: FormatKind.audio,
      formatId: '140',
      hasAudio: true,
      playUrl: 'https://x/a',
    );
    expect(streamSourceFor(const <FormatOption>[audio]), isNull);
  });
}
