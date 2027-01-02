import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/download_progress.dart';

void main() {
  test('نسبة المحرك بتتحول لسقف ٩٩ ومش بتعديه', () {
    expect(transferPercent(0), 0);
    expect(transferPercent(50), closeTo(49.5, 0.01));
    expect(transferPercent(99), closeTo(98.01, 0.01));
    expect(transferPercent(100), transferCeiling);
    // أي رقم غريب من المحرك (١٢٠ أو NaN) مايكسرش الشريط.
    expect(transferPercent(120), transferCeiling);
    expect(transferPercent(double.nan), 0);
  });

  test('الشريط بيمشي لقدام بس ومابيتخطاش ٩٩ خلال النقل', () {
    var last = -1.0;
    for (var raw = 0.0; raw <= 100.0; raw += 0.5) {
      final mapped = transferPercent(raw);
      expect(mapped, greaterThanOrEqualTo(last));
      expect(mapped, lessThanOrEqualTo(transferCeiling));
      last = mapped;
    }
  });

  test('البايتات الحقيقية: فيديو + صوت مجموعين', () {
    expect(bytesPercent(done: 0, total: 1000), 0);
    expect(bytesPercent(done: 500, total: 1000), closeTo(49.5, 0.01));
    expect(bytesPercent(done: 1000, total: 1000), transferCeiling);
    // إجمالي مجهول: مفيش نسبة كاذبة.
    expect(bytesPercent(done: 500, total: 0), 0);
  });

  test('مراحل الشغل المحلي بكلماتها', () {
    // الدمج واللزق بقوا «بيجهّز الفيديو…»: مفيش كلام تقني للمستخدم.
    expect(postStageLabel(postStageFromCode('merge')), 'بيجهّز الفيديو…');
    expect(postStageLabel(postStageFromCode('mux')), 'بيجهّز الفيديو…');
    expect(postStageLabel(postStageFromCode('trim')), 'بيقص الفيديو…');
    // النشر مرحلة لوحدها: كان بيفضل ٩٩ ساكتة وهو بينسخ الملف للجاليري.
    expect(postStageLabel(postStageFromCode('publish')), 'بيحفظ الملف…');
    expect(postStageLabel(postStageFromCode('verify')), 'بيتأكد إن الملف سليم…');
    expect(postStageLabel(postStageFromCode('burn')), 'بيظهر الترجمة…');
    expect(postStageLabel(postStageFromCode('finalize')), 'بيجهّز الملف النهائي…');
    expect(postStageLabel(postStageFromCode(null)), '');
    expect(postStageFromCode('anything'), PostStage.none);
    // نسبة المرحلة المحلية: بتتعرض جنب الاسم، والشريط بيفضل على ٩٩.
    expect(postStageLine('بيقص الفيديو…', null), 'بيقص الفيديو…');
    expect(postStageLine('بيقص الفيديو…', 42.4), 'بيقص الفيديو… 42%');
    expect(postStageLine('', 42), '');
    expect(postStageLine('بيجهّز الفيديو…', 0), 'بيجهّز الفيديو… 0%');
  });

  test('إعادة المحاولة بعد ٨٥٪ مابتوصّلش الصف لصفر', () {
    // تقرير الجهاز: التنزيل وصل ٨٥٪، الطلب وقع، والصف رجع صفر.
    expect(percentAfterRetry(percent: 85, downloadedBytes: 120000000), 85);
    // محاولة مافيهاش ولا بايت: مفيش حاجة تتحفظ، والصفر هو الحقيقة.
    expect(percentAfterRetry(percent: 0, downloadedBytes: 0), 0);
    expect(percentAfterRetry(percent: 0, downloadedBytes: null), 0);
  });

  group('سرعة متجدّدة', () {
    test('بتقيس الحركة الحقيقية على النافذة', () {
      final meter = SpeedMeter(window: const Duration(seconds: 3));
      meter.add(at: Duration.zero, bytes: 0);
      meter.add(at: const Duration(seconds: 1), bytes: 1000000);
      meter.add(at: const Duration(seconds: 2), bytes: 2000000);
      expect(meter.bytesPerSecond, closeTo(1000000, 1));
    });

    test('بتوصل صفر لما البايتات تقف', () {
      final meter = SpeedMeter(window: const Duration(seconds: 2));
      meter.add(at: Duration.zero, bytes: 0);
      meter.add(at: const Duration(seconds: 1), bytes: 500000);
      expect(meter.bytesPerSecond, greaterThan(0));
      // أربع ثواني من غير بايت جديد: النافذة بتفضى والسرعة بترجع صفر.
      meter.add(at: const Duration(seconds: 4), bytes: 500000);
      meter.add(at: const Duration(seconds: 5), bytes: 500000);
      expect(meter.bytesPerSecond, 0);
    });

    test('عيّنة واحدة مش سرعة', () {
      final meter = SpeedMeter();
      meter.add(at: Duration.zero, bytes: 10);
      expect(meter.bytesPerSecond, 0);
    });
  });

  group('سرعة ووقت باقي على المسار المباشر', () {
    test('سرعة من بايتات حقيقية', () {
      expect(
        transferSpeed(done: 2000000, elapsed: const Duration(seconds: 2)),
        1000000,
      );
      // من غير بايتات أو من غير وقت: مفيش سرعة، ومش رقم مخترع.
      expect(transferSpeed(done: 0, elapsed: const Duration(seconds: 2)), 0);
      expect(transferSpeed(done: 100, elapsed: Duration.zero), 0);
    });

    test('الوقت الباقي بيتحسب من الإجمالي والسرعة', () {
      expect(transferEta(done: 500, total: 1000, speed: 250), 2);
      // خلص فعلًا: صفر مش null.
      expect(transferEta(done: 1000, total: 1000, speed: 250), 0);
      // إجمالي مجهول أو سرعة صفر: مفيش تقدير.
      expect(transferEta(done: 10, total: 0, speed: 250), isNull);
      expect(transferEta(done: 10, total: 1000, speed: 0), isNull);
    });

    test('الإجمالي: هيدر الرد الأول، وبعده حجم بيانات الصيغة', () {
      // يوتيوب بيردّ من غير Content-Length: من غير الاحتياطي ده النسبة
      // كانت بتقف على صفر لحد النشر.
      expect(transferTotal(headerTotal: 900, expectedTotal: 1000), 900);
      expect(transferTotal(headerTotal: null, expectedTotal: 1000), 1000);
      expect(transferTotal(headerTotal: 0, expectedTotal: 1000), 1000);
      expect(transferTotal(headerTotal: null, expectedTotal: null), 0);
    });

    test('مسار واحد: النسبة بتطلع من أول بايت لحد ٩٩', () {
      var last = -1.0;
      for (var done = 0; done <= 1000; done += 50) {
        final percent = bytesPercent(done: done, total: 1000);
        expect(percent, greaterThanOrEqualTo(last));
        last = percent;
      }
      expect(last, transferCeiling);
    });

    test('مسارين (فيديو وصوت): رقم واحد صاعد من غير قفزة', () {
      const videoTotal = 900;
      const audioTotal = 100;
      var last = -1.0;
      // الفيديو بيكمّل، وبعده الصوت بيبدأ من صفر — الرقم المركّب لازم يفضل
      // صاعد في الحالتين.
      for (var video = 0; video <= videoTotal; video += 90) {
        final percent = combinedTransferPercent(
          done: <int>[video, 0],
          total: <int>[videoTotal, audioTotal],
        );
        expect(percent, greaterThanOrEqualTo(last));
        last = percent;
      }
      for (var audio = 0; audio <= audioTotal; audio += 10) {
        final percent = combinedTransferPercent(
          done: <int>[videoTotal, audio],
          total: <int>[videoTotal, audioTotal],
        );
        expect(percent, greaterThanOrEqualTo(last));
        last = percent;
      }
      expect(last, transferCeiling);
      // إجمالي مجهول لأي مسار: صفر، مش نسبة وهمية.
      expect(
        combinedTransferPercent(done: <int>[10, 0], total: <int>[100, 0]),
        0,
      );
    });

    test('النسبة اللي بتطلع من البايتات ماتعديش ٩٩ وماتنزلش', () {
      var last = -1.0;
      for (var done = 0; done <= 1000; done += 37) {
        final percent = bytesPercent(done: done, total: 1000);
        expect(percent, lessThanOrEqualTo(transferCeiling));
        expect(percent, greaterThanOrEqualTo(last));
        last = percent;
      }
      expect(bytesPercent(done: 1000, total: 1000), transferCeiling);
    });
  });
}
