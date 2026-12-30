import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/dash_manifest.dart';

FormatOption _video({
  required String itag,
  required int height,
  String mimeType = 'video/mp4',
  String codec = 'avc1',
  String initRange = '0-700',
  String indexRange = '701-1200',
}) => FormatOption(
  id: 'fast-v-$itag',
  label: '${height}p',
  sub: 'MP4',
  kind: FormatKind.video,
  height: height,
  playUrl: 'https://rr1---sn-x.googlevideo.com/videoplayback?itag=$itag&x=1',
  codec: codec,
  itag: itag,
  mimeType: mimeType,
  codecs: 'avc1.64001f',
  initRange: initRange,
  indexRange: indexRange,
  bandwidth: 1500000,
);

FormatOption _audio({String itag = '140'}) => FormatOption(
  id: 'fast-a-$itag',
  label: 'صوت',
  sub: 'MP4',
  kind: FormatKind.audio,
  playUrl: 'https://rr1---sn-x.googlevideo.com/videoplayback?itag=$itag&x=1',
  itag: itag,
  mimeType: 'audio/mp4',
  codecs: 'mp4a.40.2',
  initRange: '0-600',
  indexRange: '601-900',
  bandwidth: 128000,
);

void main() {
  test('بياخد 720p H.264 وصوت 140', () {
    final pick = dashPickFor(<FormatOption>[
      _video(itag: '137', height: 1080),
      _video(itag: '136', height: 720),
      _video(itag: '134', height: 360),
      _audio(itag: '139'),
      _audio(),
    ]);
    expect(pick, isNotNull);
    // ABR: كل الجودات اللي تحت 720p موجودة، مرتبة بمعدل البت.
    expect(pick!.videos.map((v) => v.itag).toList(), <String>['134', '136']);
    expect(pick.video.itag, '136');
    expect(pick.audio.itag, '140');
  });

  test('ماياخدش webm ولا فيديو من غير نطاقات', () {
    final pick = dashPickFor(<FormatOption>[
      _video(itag: '248', height: 720, mimeType: 'video/webm', codec: 'vp9'),
      _video(itag: '136', height: 720, indexRange: ''),
      _audio(),
    ]);
    expect(pick, isNull);
  });

  test('المانيفست فيه التمثيلين والنطاقات والرابط مستشفي', () {
    final pick = dashPickFor(<FormatOption>[
      _video(itag: '136', height: 720),
      _audio(),
    ])!;
    final mpd = buildDashManifest(pick: pick, durationSeconds: 225);
    expect(mpd, contains('mediaPresentationDuration="PT225S"'));
    expect(mpd, contains('<BaseURL>https://rr1---sn-x.googlevideo.com/videoplayback?itag=136&amp;x=1</BaseURL>'));
    expect(mpd, contains('indexRange="701-1200"'));
    expect(mpd, contains('<Initialization range="0-700"/>'));
    expect(mpd, contains('id="safi-v-136"'));
    expect(mpd, contains('id="safi-a"'));
    expect(mpd, contains('mimeType="audio/mp4"'));
    // رابط خام بـ& غير مستشفي بيكسر XML.
    expect(mpd.contains('itag=136&x=1'), isFalse);
  });

  test('مدة صفر مابتكسرش المانيفست', () {
    final pick = dashPickFor(<FormatOption>[
      _video(itag: '136', height: 720),
      _audio(),
    ])!;
    expect(buildDashManifest(pick: pick, durationSeconds: 0), contains('PT1S'));
  });
}
