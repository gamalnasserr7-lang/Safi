import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';

/// نسخ العملاء لازم تطابق اللي في yt-dlp المحزومة جوه التطبيق:
/// `yt_dlp/extractor/youtube/_base.py` → INNERTUBE_CLIENTS (2026.12.12).
/// نسخة قديمة = رد رفض قصير من غير تفاصيل.
void main() {
  test('ANDROID: 20.10.38 وuser agent مطابق', () {
    final ctx = InnerTube.clientContext('ANDROID');
    expect(ctx['clientVersion'], '20.10.38');
    expect(ctx['userAgent'], 'com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip');
    expect(ctx['androidSdkVersion'], 30);
  });

  test('ANDROID_VR: 1.65.10 وQuest 3 وAndroid 12L', () {
    final ctx = InnerTube.clientContext('ANDROID_VR');
    expect(ctx['clientVersion'], '1.65.10');
    expect(ctx['deviceModel'], 'Quest 3');
    expect(ctx['osVersion'], '12L');
    expect(ctx['userAgent'], contains('1.65.10'));
    expect(ctx['userAgent'], contains('Android 12L'));
  });

  test('WEB: النسخة الحالية', () {
    expect(InnerTube.clientContext('WEB')['clientVersion'], '2.20250925.01.00');
  });

  test('مفيش مفتاح API في السياق: المحرك المحزوم مابيبعتش واحد', () {
    for (final name in <String>['ANDROID', 'ANDROID_VR', 'WEB']) {
      final ctx = InnerTube.clientContext(name);
      expect(ctx.containsKey('apiKey'), isFalse, reason: name);
    }
  });
}
