import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// الدمج المباشر بيعتمد على `MediaMuxer` وحده، وffmpeg خرج من المسار.
///
/// ليه ده اختبار على الملف نفسه: الترتيب جوّه الكود الأصلي (Kotlin)، ومفيش
/// اختبار Dart بيشغّل Kotlin. الحراسة هنا بتقول إن أول أداة بتتنادى في
/// `muxParts` هي الموكسر، وإن ffmpeg مايتناداش قبلها — اللي بيتأكد منه على
/// الجهاز هو سطر التقرير `mux=MediaMuxer` أو `mux=ffmpeg`.
void main() {
  final source = File(
    'android/app/src/main/kotlin/com/safi/safi_app/YtdlpPlugin.kt',
  ).readAsStringSync();

  test('muxParts بينادي MediaMuxer ومابيناديش ffmpeg', () {
    final start = source.indexOf('private fun muxParts(');
    expect(start, greaterThan(0), reason: 'muxParts مش موجودة');
    final end = source.indexOf('private fun mergeWithFfmpeg(', start);
    expect(end, greaterThan(start), reason: 'نهاية muxParts مش واضحة');
    final body = source.substring(start, end);

    expect(body.contains('FastMediaMuxer.muxMp4('), isTrue,
        reason: 'الموكسر مش في muxParts');
    expect(body.contains('mergeWithFfmpeg('), isFalse,
        reason: 'ffmpeg لسه في مسار الدمج');
  });

  test('مسار الدمج بقى على المحرك، ومفيش تنزيل عريان في الطريق', () {
    // قبل كده كان downloadMerged بينزّل بـHttpURLConnection عريان وبيدمج
    // بـmuxParts. الاتنين اتشالوا: المحرك هو اللي بينزّل ويدمج، لأنه الوحيد
    // اللي بيتعامل مع الـUA والـn والـpoToken وإعادة المحاولة.
    final start = source.indexOf('private fun downloadMerged(');
    final body = source.substring(start, start + 6000);
    expect(body.contains('downloadThroughEngine('), isTrue,
        reason: 'التنزيل مش على المحرك');
    expect(body.contains('buildMergedSelector('), isTrue,
        reason: 'مفيش اختيار صف فيديو+صوت للمحرك');
    expect(body.contains('height = height'), isTrue,
        reason: 'الارتفاع مش بيوصل لسلسلة البدائل');
    expect(body.contains('fetchStream('), isFalse,
        reason: 'التنزيل العريان لسه في المسار');
    expect(body.contains('muxParts('), isFalse,
        reason: 'الدمج بقى على المحرك، مش على الموكسر بتاعنا');

    // الخيارات نفسها جوّه دالة المحرك.
    final engineStart = source.indexOf('private fun downloadThroughEngine(');
    expect(engineStart, greaterThan(0), reason: 'downloadThroughEngine مش موجودة');
    // نهاية الدالة هي أول `private fun` بعدها، مش طول ثابت: الدالة كبرت
    // والنافذة الثابتة كانت بتقص قبل destroyProcessById.
    final engineEnd = source.indexOf('private fun ', engineStart + 10);
    expect(engineEnd, greaterThan(engineStart), reason: 'نهاية الدالة مش واضحة');
    final engine = source.substring(engineStart, engineEnd);
    expect(engine.contains('addOption("-f", selector)'), isTrue,
        reason: 'المحرك مش بياخد صف الفيديو والصوت');
    expect(engine.contains('addOption("--merge-output-format", "mp4")'), isTrue,
        reason: 'المحرك مش مأمور يدمج mp4');
    expect(engine.contains('destroyProcessById('), isTrue,
        reason: 'الإلغاء مش بيقتل العملية');

    // الـitag تفضيل مش شرط: المحرك ممكن ماعندهوش AV1 خالص.
    final selStart = source.indexOf('private fun buildMergedSelector(');
    expect(selStart, greaterThan(0), reason: 'buildMergedSelector مش موجودة');
    final sel = source.substring(selStart, selStart + 900);
    expect(sel.contains('/bv*[height<=\$height][ext=mp4]+ba[ext=m4a]'), isTrue,
        reason: 'مفيش بديل بنفس الارتفاع');
    expect(sel.contains('/b"'), isTrue, reason: 'مفيش آخر بديل');
  });

  test('سطر التقرير بيقول مين دمج الملف', () {
    expect(source.contains('mux=" + (directMuxers[jobId] ?: "?")'), isTrue);
  });
}
