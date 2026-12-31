import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/storage_guard.dart';

void main() {
  test('مساحة كفاية: مفيش تحذير', () {
    expect(
      storageWarning(freeBytes: 5 * 1024 * 1024 * 1024, expectedBytes: 100 * 1024 * 1024),
      isNull,
    );
  });

  test('مساحة قليلة: تحذير بالرقم', () {
    final warning = storageWarning(
      freeBytes: 300 * 1024 * 1024,
      expectedBytes: 900 * 1024 * 1024,
    );
    expect(warning, isNotNull);
    expect(warning, contains('300'));
    expect(warning, contains('م.ب'));
  });

  test('الحجم مش معروف: الهامش لوحده هو الحد', () {
    expect(storageWarning(freeBytes: 500 * 1024 * 1024, expectedBytes: null), isNull);
    expect(storageWarning(freeBytes: 50 * 1024 * 1024, expectedBytes: null), isNotNull);
  });

  test('مساحة مش معروفة: مفيش تحذير كاذب', () {
    expect(storageWarning(freeBytes: null, expectedBytes: 10), isNull);
    expect(storageWarning(freeBytes: 0, expectedBytes: 10), isNull);
  });
}
