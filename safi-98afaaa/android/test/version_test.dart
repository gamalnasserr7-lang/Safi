import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/error_mapper.dart';

/// رقم الإصدار ليه مصدر واحد: pubspec.yaml. الاختبار ده بيفشل لو الرقم اللي في
/// الكود اختلف عنه، عشان تقرير الخطأ مايقولش رقم غلط.
void main() {
  test('رقم الإصدار في الكود هو نفسه اللي في pubspec', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((row) => row.startsWith('version:'));
    final declared = line.split(':').last.trim().split('+').first;
    expect(safiAppVersion, declared);
  });
}
