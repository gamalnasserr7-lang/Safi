import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// كلمات ممنوعة في الكود اللي بيتوزّع، جوّه التعليقات كمان.
///
/// «حرق» كانت بتظهر في نصوص المستخدم وفي التعليقات، والطلب إنها تختفي
/// خالص والكلام يبقى «إظهار». الاختبار ده بيفشّل الـCI لو رجعت تاني،
/// زي زرار المشاهدة القديم.
const List<String> banned = <String>['حرق'];

void main() {
  test('مفيش كلمة ممنوعة في مصادر الإنتاج', () {
    final roots = <String>['lib', 'android/app/src/main/kotlin'];
    final hits = <String>[];
    for (final root in roots) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File) continue;
        final name = entity.path;
        if (!(name.endsWith('.dart') ||
            name.endsWith('.kt') ||
            name.endsWith('.xml'))) {
          continue;
        }
        final text = entity.readAsStringSync();
        for (final word in banned) {
          if (text.contains(word)) hits.add('$name: $word');
        }
      }
    }
    expect(hits, isEmpty, reason: 'كلمات ممنوعة: ${hits.join(', ')}');
  });
}
