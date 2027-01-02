import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/subtitle_export.dart';

Cue cue(int second, String text) => Cue(
      start: Duration(seconds: second),
      end: Duration(seconds: second + 1),
      text: text,
    );

void main() {
  test('سطور المعلومات: اللي موجود بس، والتاريخ في الآخر', () {
    final lines = exportMetaLines(
      channelName: 'قناة طبخ',
      duration: '3:43',
      language: 'العربية',
      savedAt: DateTime(2027, 1, 1),
    );
    expect(lines, <String>['قناة طبخ', 'المدة: 3:43', 'اللغة: العربية', '2027-01-01']);
    // مفيش قيم = مفيش سطور فاضية.
    expect(exportMetaLines(savedAt: DateTime(2027, 1, 1)), <String>['2027-01-01']);
  });

  test('مفيش فقرات = مفيش محاولة حفظ', () async {
    final result = await exportSubtitleDocument(title: 'x', cues: const <Cue>[]);
    expect(result.ok, isFalse);
  });
}
