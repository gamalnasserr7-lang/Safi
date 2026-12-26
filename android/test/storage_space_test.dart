import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/ytdlp_service.dart';

void main() {
  test('قراءة غير معروفة بتتعامل بأمان', () {
    const unknown = StorageSpace.unknown;
    expect(unknown.isKnown, isFalse);
    expect(unknown.usedFraction, 0);
    expect(unknown.freeBytes, 0);
  });

  test('النسبة المستخدمة بتتحسب صح', () {
    const quarter = StorageSpace(freeBytes: 75, totalBytes: 100);
    expect(quarter.isKnown, isTrue);
    expect(quarter.usedFraction, closeTo(0.25, 0.0001));

    const empty = StorageSpace(freeBytes: 100, totalBytes: 100);
    expect(empty.usedFraction, 0);

    const full = StorageSpace(freeBytes: 0, totalBytes: 100);
    expect(full.usedFraction, 1);
  });

  test('أرقام غريبة بتتحصر بين ٠ و١', () {
    const negativeFree = StorageSpace(freeBytes: -50, totalBytes: 100);
    expect(negativeFree.usedFraction, 1);

    const moreFreeThanTotal = StorageSpace(freeBytes: 200, totalBytes: 100);
    expect(moreFreeThanTotal.usedFraction, 0);
  });

  test('مساحة كلية صفر مابتقسمش على صفر', () {
    const zero = StorageSpace(freeBytes: 0, totalBytes: 0);
    expect(zero.usedFraction, 0);
    expect(zero.isKnown, isFalse);
  });

  test('أرقام حقيقية بالجيجا', () {
    const space = StorageSpace(freeBytes: 23 * 1024 * 1024 * 1024, totalBytes: 64 * 1024 * 1024 * 1024);
    expect(space.usedFraction, closeTo(0.640625, 0.0001));
  });
}
