import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/watch_prepare.dart';

/// الدوسة على علامة التشغيل بتشغّل على طول: مين الجودة اللي بتتجهّز؟
void main() {
  FormatOption v(String label, int? height, {bool hasAudio = false}) => FormatOption(
        id: label,
        label: label,
        sub: '',
        kind: FormatKind.video,
        height: height,
        hasAudio: hasAudio,
      );

  test('أصغر جودة من غير صوت = أسرع تشغيل', () {
    final source = watchSourceFor(<FormatOption>[v('1080p', 1080), v('360p', 360), v('720p', 720)]);
    expect(source?.label, '360p');
  });

  test('لو كله فيه صوت بنشغّل الأصغر زي ما هو', () {
    final source = watchSourceFor(<FormatOption>[
      v('1080p', 1080, hasAudio: true),
      v('480p', 480, hasAudio: true),
    ]);
    expect(source?.label, '480p');
  });

  test('الصوت بس أو قايمة فاضية: مفيش حاجة تتشغّل', () {
    final audio = FormatOption(id: 'a', label: 'صوت', sub: '', kind: FormatKind.audio);
    expect(watchSourceFor(<FormatOption>[audio]), isNull);
    expect(watchSourceFor(const <FormatOption>[]), isNull);
  });

  test('الارتفاع مش معروف مايكسرش الترتيب', () {
    final source = watchSourceFor(<FormatOption>[v('a', null), v('b', 720)]);
    expect(source, isNotNull);
  });
}
