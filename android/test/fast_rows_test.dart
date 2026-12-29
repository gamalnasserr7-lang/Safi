import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';
import 'package:safi_app/models/models.dart';

/// صفوف الجودة من رد InnerTube: القايمة تتملي في ثانية بدل صفر جودات،
/// والصفوف دي للمشاهدة بس.
void main() {
  const body = '{"videoDetails":{"title":"فيديو","lengthSeconds":"60"},'
      '"streamingData":{"formats":[],'
      '"adaptiveFormats":['
      '{"itag":137,"url":"https://v.example/1080","mimeType":"video/mp4","height":1080,"contentLength":"25000000"},'
      '{"itag":136,"url":"https://v.example/720","mimeType":"video/mp4","height":720,"contentLength":"12000000"},'
      '{"itag":140,"url":"https://a.example/audio","mimeType":"audio/mp4"},'
      '{"itag":251,"url":"https://a.example/audio2","mimeType":"audio/webm"}'
      ']}}';

  test('الفيديو بيطلع فوق، وصوت واحد بس', () {
    final player = InnerTube.parsePlayer(body)!;
    expect(player.progressiveCount, 0);
    expect(player.adaptiveCount, 4);
    final video = player.fastFormats.where((f) => f.kind == FormatKind.video).toList();
    final audio = player.fastFormats.where((f) => f.kind == FormatKind.audio).toList();
    expect(video.length, 2);
    expect(video.first.label, '1080p');
    expect(video.first.height, 1080);
    expect(video.first.sizeBytes, 25000000);
    expect(audio.length, 1, reason: 'صوت واحد يكفي');
  });

  test('صفوف InnerTube مالهاش formatId: التنزيل عليها مقفول', () {
    final player = InnerTube.parsePlayer(body)!;
    for (final row in player.fastFormats) {
      expect(row.formatId, isNull, reason: row.label);
      expect(row.playUrl, isNotNull, reason: row.label);
    }
  });

  test('المسار: progressive الأول، وبعده DASH، وبعده HLS، وبعده صامت', () {
    const progressive = '{"streamingData":{"formats":[{"url":"https://p.example/1","mimeType":"video/mp4","height":360}]}}';
    expect(earlyStreamOf(progressive)!.kind, 'progressive');

    const dash = '{"streamingData":{"dashManifestUrl":"https://d.example/m.mpd",'
        '"adaptiveFormats":[{"url":"https://v.example/1","mimeType":"video/mp4","height":1080}]}}';
    expect(earlyStreamOf(dash)!.kind, 'dash');
    expect(earlyStreamOf(dash)!.silent, isFalse);

    const hls = '{"streamingData":{"hlsManifestUrl":"https://h.example/m.m3u8"}}';
    expect(earlyStreamOf(hls)!.kind, 'hls');

    const onlyVideo = '{"streamingData":{"adaptiveFormats":[{"url":"https://v.example/1","mimeType":"video/mp4","height":1080}]}}';
    final silent = earlyStreamOf(onlyVideo)!;
    expect(silent.kind, 'videoOnly');
    expect(silent.silent, isTrue);
    expect(silent.url, 'https://v.example/1');
  });
}

/// مساعد للاختبار: الرابط المبكّر من جسم /player.
EarlyStream? earlyStreamOf(String raw) {
  final player = InnerTube.parsePlayer(raw);
  if (player == null) return null;
  if (player.streamUrl == null) return null;
  return EarlyStream(player.streamUrl!, player.streamLabel ?? '', kind: player.streamKind);
}
