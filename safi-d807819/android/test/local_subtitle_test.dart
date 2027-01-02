import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// الترجمة اللي جنب الفيديو: بتتلاقى وبتتقري من الملف نفسه.
///
/// ده المسار اللي المشغّل بيمشي فيه لملف منزّل: مفيش شبكة ومفيش رابط،
/// والملف اللي جنب الفيديو هو المصدر.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safi_subs');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  const vtt = '''WEBVTT

00:00:01.000 --> 00:00:03.000
أول سطر

00:00:04.000 --> 00:00:06.000
تاني سطر
''';

  test('ملف .vtt بنفس اسم الفيديو بيتلاقى ويتقري', () async {
    final video = File('${dir.path}/الفيديو.mp4');
    await video.writeAsBytes(const <int>[0]);
    await File('${dir.path}/الفيديو.vtt').writeAsString(vtt);

    final sidecar = await sidecarFileFor(videoPath: video.path);
    expect(sidecar, isNotNull);
    expect(sidecar, endsWith('الفيديو.vtt'));

    final cues = await readLocalCues(sidecar!);
    expect(cues, isNotNull);
    expect(cues!.length, 2);
    expect(cues.first.text, contains('أول سطر'));
  });

  test('ملف بلغة في النص بيتلاقى كمان', () async {
    final video = File('${dir.path}/clip.mp4');
    await video.writeAsBytes(const <int>[0]);
    await File('${dir.path}/clip.ar.vtt').writeAsString(vtt);

    final sidecar = await sidecarFileFor(videoPath: video.path);
    expect(sidecar, endsWith('clip.ar.vtt'));
  });

  test('المسار المحفوظ مع العنصر بيكسب لو الملف موجود', () async {
    final video = File('${dir.path}/v.mp4');
    await video.writeAsBytes(const <int>[0]);
    final saved = File('${dir.path}/custom.srt');
    await saved.writeAsString('1\n00:00:01,000 --> 00:00:02,000\nسطر\n');
    await File('${dir.path}/v.vtt').writeAsString(vtt);

    final sidecar = await sidecarFileFor(videoPath: video.path, savedPath: saved.path);
    expect(sidecar, saved.path);
  });

  test('مفيش ترجمة جنب الفيديو: null مش مسار وهمي', () async {
    final video = File('${dir.path}/alone.mp4');
    await video.writeAsBytes(const <int>[0]);
    expect(await sidecarFileFor(videoPath: video.path), isNull);
    expect(await readLocalCues('${dir.path}/nope.vtt'), isNull);
  });
}
