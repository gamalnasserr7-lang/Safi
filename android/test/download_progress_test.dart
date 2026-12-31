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
    expect(postStageLabel(postStageFromCode('merge')), 'بيدمج الصوت والصورة…');
    expect(postStageLabel(postStageFromCode('trim')), 'بيقص الفيديو…');
    expect(postStageLabel(postStageFromCode('burn')), 'بيظهر الترجمة…');
    expect(postStageLabel(postStageFromCode('finalize')), 'بيجهّز الملف النهائي…');
    expect(postStageLabel(postStageFromCode(null)), '');
    expect(postStageFromCode('anything'), PostStage.none);
  });
}
