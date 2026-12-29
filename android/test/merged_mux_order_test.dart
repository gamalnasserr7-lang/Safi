import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// الدمج المباشر بيجرب `MediaMuxer` الأول، وffmpeg وراه.
///
/// ليه ده اختبار على الملف نفسه: الترتيب جوّه الكود الأصلي (Kotlin)، ومفيش
/// اختبار Dart بيشغّل Kotlin. الحراسة هنا بتقول إن أول أداة بتتنادى في
/// `muxParts` هي الموكسر، وإن ffmpeg مايتناداش قبلها — اللي بيتأكد منه على
/// الجهاز هو سطر التقرير `mux=MediaMuxer` أو `mux=ffmpeg`.
void main() {
  final source = File(
    'android/app/src/main/kotlin/com/safi/safi_app/YtdlpPlugin.kt',
  ).readAsStringSync();

  test('muxParts بينادي MediaMuxer قبل ffmpeg', () {
    final start = source.indexOf('private fun muxParts(');
    expect(start, greaterThan(0), reason: 'muxParts مش موجودة');
    final end = source.indexOf('private fun mergeWithFfmpeg(', start);
    expect(end, greaterThan(start), reason: 'نهاية muxParts مش واضحة');
    final body = source.substring(start, end);

    final muxer = body.indexOf('FastMediaMuxer.muxMp4(');
    final ffmpeg = body.indexOf('mergeWithFfmpeg(');
    expect(muxer, greaterThan(0), reason: 'الموكسر مش في muxParts');
    expect(ffmpeg, greaterThan(muxer), reason: 'ffmpeg بيتنادي قبل الموكسر');
  });

  test('مسار الدمج المباشر بيعدي على muxParts ومابيناديش ffmpeg على طول', () {
    final start = source.indexOf('private fun downloadMerged(');
    final body = source.substring(start, start + 6000);
    expect(body.contains('muxParts('), isTrue);
    expect(
      body.contains('mergeWithFfmpeg(videoFile, audioFile, merged)'),
      isFalse,
      reason: 'الدمج المباشر لسه بينادي ffmpeg على طول',
    );
  });

  test('سطر التقرير بيقول مين دمج الملف', () {
    expect(source.contains('mux=" + (directMuxers[jobId] ?: "?")'), isTrue);
  });
}
