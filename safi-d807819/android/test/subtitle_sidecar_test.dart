import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// الترجمة المحفوظة لازم تتلاقى مهما كانت لغتها.
///
/// مسار MediaStore اللي بيتحفظ مع العنصر نسبي («Movies/Safi/الاسم.fr.srt»)،
/// والملف الحقيقي جنب الفيديو بنفس الاسم. البحث القديم كان بيدوّر على
/// ar و en بس، فأي لغة تانية كانت بتتحفظ وماتتلاقاش.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('safi-sidecar');
  });

  tearDown(() async {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('مسار نسبي: الملف بيتلاقى جنب الفيديو بلغته', () async {
    final video = File('${dir.path}/العنوان.mp4')..writeAsStringSync('v');
    File('${dir.path}/العنوان.fr.srt').writeAsStringSync('1\n00:00:01,000 --> 00:00:02,000\nمرحبا\n');
    final found = await sidecarFileFor(
      videoPath: video.path,
      savedPath: 'Movies/Safi/العنوان.fr.srt',
    );
    expect(found, '${dir.path}/العنوان.fr.srt');
  });

  test('مسار مطلق موجود بيرجع زي ما هو', () async {
    final video = File('${dir.path}/العنوان.mp4')..writeAsStringSync('v');
    final sub = File('${dir.path}/العنوان.de.srt')..writeAsStringSync('1\n');
    final found = await sidecarFileFor(
      videoPath: video.path,
      savedPath: sub.path,
    );
    expect(found, sub.path);
  });

  test('المسار المحفوظ بيغلب ملف بنفس الاسم جنب الفيديو', () async {
    final video = File('${dir.path}/العنوان.mp4')..writeAsStringSync('v');
    // ملف قديم بنفس الاسم جنب الفيديو، من تنزيل سابق.
    File('${dir.path}/العنوان.fr.srt').writeAsStringSync('قديم');
    final other = await Directory.systemTemp.createTemp('safi-saved');
    addTearDown(() {
      if (other.existsSync()) other.deleteSync(recursive: true);
    });
    final saved = File('${other.path}/العنوان.fr.srt')..writeAsStringSync('جديد');
    final found = await sidecarFileFor(
      videoPath: video.path,
      savedPath: saved.path,
    );
    expect(found, saved.path);
  });

  test('مفيش ترجمة: null', () async {
    final video = File('${dir.path}/العنوان.mp4')..writeAsStringSync('v');
    expect(
      await sidecarFileFor(
        videoPath: video.path,
        savedPath: 'Movies/Safi/العنوان.fr.srt',
      ),
      isNull,
    );
  });
}
