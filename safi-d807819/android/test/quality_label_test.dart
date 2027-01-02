import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/fast_sources.dart';

void main() {
  test('الصفوف السريعة مافيهاش SD ولا HD ولا أرقام مخترعة', () {
    const source = FastSource(
      kind: 'facebook_fast',
      title: 'فيديو',
      url: 'https://x/page',
      hdUrl: 'https://x/hd.mp4',
      sdUrl: 'https://x/sd.mp4',
      durationSeconds: 30,
    );
    final labels = source.toMediaInfo().formats.map((f) => f.label).toList();
    expect(labels, isNot(contains('HD')));
    expect(labels, isNot(contains('SD')));
    // الأبعاد مش معروفة من الصفحة: مفيش رقم بيتقال.
    expect(
      source.toMediaInfo().formats.every((f) => f.height == null),
      isTrue,
    );
  });
}
