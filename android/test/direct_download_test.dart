import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/direct_download.dart';
import 'package:safi_app/services/ytdlp_service.dart';

FormatOption _video({String? url = 'https://x/v', String id = 'v'}) => FormatOption(
      id: id,
      label: '720p',
      sub: 'MP4',
      kind: FormatKind.video,
      height: 720,
      playUrl: url,
    );

FormatOption _audio({String? url = 'https://x/a', int size = 1200000, String id = 'a'}) => FormatOption(
      id: id,
      label: 'صوت',
      sub: 'MP4',
      kind: FormatKind.audio,
      sizeBytes: size,
      playUrl: url,
    );

void main() {
  test('اختيار الصوت: أكبر صف صوت عنده رابط', () {
    final chosen = audioRowFor(<FormatOption>[
      _audio(id: 'a-low', size: 300000),
      _audio(id: 'a-high', size: 1800000),
      _audio(id: 'a-no-url', url: null, size: 9000000),
      _video(),
    ]);
    expect(chosen?.id, 'a-high');
  });

  test('مفيش صوت صالح: الصف مايتعرضش', () {
    final formats = <FormatOption>[_video(), _audio(url: null)];
    expect(audioRowFor(formats), isNull);
    expect(canDeliverMerged(_video(), formats), isFalse);
  });

  test('صف المحرك (formatId) بيتنزّل من غير مسار صوت منفصل', () {
    const engineRow = FormatOption(
      id: 'v720',
      label: '720p',
      sub: 'MP4',
      kind: FormatKind.video,
      height: 720,
      formatId: 'v720',
      hasAudio: true,
    );
    expect(canDeliverMerged(engineRow, const <FormatOption>[engineRow]), isTrue);
  });

  test('فيديو برابط + صوت برابط: الصف يتعرض', () {
    expect(canDeliverMerged(_video(), <FormatOption>[_video(), _audio()]), isTrue);
  });

  test('فيديو من غير رابط: مايتعرضش', () {
    expect(canDeliverMerged(_video(url: null), <FormatOption>[_audio()]), isFalse);
  });

  test('صفوف الشيت: أربع جودات، وبس اللي ينفع يتنزّل', () {
    FormatOption video(int height) => FormatOption(
          id: 'v$height',
          label: '${height}p',
          sub: 'MP4',
          kind: FormatKind.video,
          height: height,
          playUrl: 'https://x/v$height',
        );
    // مفيش صوت في الرد: ولا صف بيتعرض، لأن ولا واحد منهم هيتسلّم.
    final noAudio = <FormatOption>[video(1080), video(720)];
    expect(deliverableVideoRows(noAudio), isEmpty);

    // فيه صوت: الصفوف الأربعة المعروفة بتتعرض.
    final withAudio = <FormatOption>[
      video(1080),
      video(720),
      video(480),
      video(360),
      _audio(),
    ];
    expect(
      deliverableVideoRows(withAudio).map((row) => row.height).toList(),
      <int>[1080, 720, 480, 360],
    );
  });

  test('أوامر ffmpeg: نسخ بدون إعادة ترميز وmoov قدام', () {
    final args = mergeArgs(
      videoPath: '/tmp/v.mp4',
      audioPath: '/tmp/a.mp4',
      outputPath: '/tmp/out.mp4',
    );
    expect(args.first, '-y');
    expect(args, containsAllInOrder(<String>['-i', '/tmp/v.mp4', '-i', '/tmp/a.mp4']));
    expect(args, containsAllInOrder(<String>['-map', '0:v:0', '-map', '1:a:0']));
    expect(args, containsAllInOrder(<String>['-c', 'copy']));
    expect(args, containsAllInOrder(<String>['-movflags', '+faststart']));
    expect(args.last, '/tmp/out.mp4');
  });

  test('جمل الفشل: عربية بسيطة، ومفيش كود تقني على الشاشة', () {
    expect(mergedDownloadMessage('TOKEN_BLOCKED'), contains('انتهى'));
    expect(mergedDownloadMessage('MERGE_FAILED'), contains('ماجمعش'));
    expect(mergedDownloadMessage('NO_SPACE'), contains('مساحة'));
    expect(mergedDownloadMessage('CANCELLED'), contains('اتوقف'));
    for (final code in <String>['TOKEN_BLOCKED', 'MERGE_FAILED', 'NO_SPACE', 'CANCELLED', 'X']) {
      final message = mergedDownloadMessage(code);
      expect(message, isNot(contains('_')), reason: 'مفيش كود تقني في $code');
      expect(RegExp(r'[A-Za-z]').hasMatch(message), isFalse, reason: 'مفيش لاتيني في $code');
    }
  });

  test('اسم الملف: العنوان والجودة، ومن غير حروف ممنوعة', () {
    expect(mergedFileName('طريقة عمل القهوة', '720p'), 'طريقة عمل القهوة 720p.mp4');
    expect(mergedFileName('a/b:c*d?e', '1080p'), 'a b c d e 1080p.mp4');
    expect(mergedFileName('   ', '360p'), 'فيديو 360p.mp4');
    final long = mergedFileName('x' * 200, '480p');
    expect(long.length, lessThanOrEqualTo(90));
    expect(long.endsWith('.mp4'), isTrue);
  });
}
