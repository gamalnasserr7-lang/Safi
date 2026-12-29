import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/direct_download.dart';

/// مسار الصوت بيتقرا من نفس اللقطة اللي الصف اتعرض منها.
///
/// الحالة اللي كسرت التنزيل: حدث جودات من المحرك استبدل القايمة، فالصف
/// اللي المستخدم شايفه لسه من InnerTube، لكن `audioRowFor` على الحالة
/// الحيّة بترجّع null — والدمج بيترفض فورًا (BAD_ARGS).
void main() {
  FormatOption videoRow({String? playUrl}) => FormatOption(
        id: 'v',
        label: '720p',
        sub: 'mp4',
        kind: FormatKind.video,
        playUrl: playUrl,
      );

  FormatOption audioRow({String? playUrl, int sizeBytes = 1024}) => FormatOption(
        id: 'a',
        label: 'صوت',
        sub: 'm4a',
        kind: FormatKind.audio,
        playUrl: playUrl,
        sizeBytes: sizeBytes,
      );

  test('صف InnerTube بياخد مسار الصوت من لقطة الشيت', () {
    final sheet = <FormatOption>[
      videoRow(playUrl: 'https://v/1'),
      audioRow(playUrl: 'https://a/1', sizeBytes: 900),
      audioRow(playUrl: 'https://a/2', sizeBytes: 2000),
    ];
    expect(
      audioUrlForDownload(row: sheet.first, sheetFormats: sheet),
      'https://a/2',
    );
  });

  test('قايمة المحرك مالهاش مسار صوت: الصف الحيّ بيدي null', () {
    final engine = <FormatOption>[
      FormatOption(id: '137', label: '1080p', sub: '', kind: FormatKind.video, formatId: '137'),
      FormatOption(id: '140', label: 'صوت', sub: '', kind: FormatKind.audio, formatId: '140'),
    ];
    expect(audioRowFor(engine), isNull);
  });

  test('صف المحرك نفسه مش محتاج مسار صوت', () {
    final engineRow = FormatOption(
      id: '137',
      label: '1080p',
      sub: '',
      kind: FormatKind.video,
      formatId: '137',
    );
    expect(
      audioUrlForDownload(row: engineRow, sheetFormats: <FormatOption>[engineRow]),
      isNull,
    );
  });

  test('صف الصوت نفسه مالوش مسار دمج', () {
    final row = audioRow(playUrl: 'https://a/1');
    expect(audioUrlForDownload(row: row, sheetFormats: <FormatOption>[row]), isNull);
  });
}
