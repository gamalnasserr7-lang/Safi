import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/share_service.dart';
import 'package:safi_app/services/url_validator.dart';

/// «لما انسخ رابط وادخل التطبيق بعد شاشة الصلاة يفتح أوتوماتيك شاشة التنزيل»:
/// الحافظة كانت بتترفض لو فيها أي مسافة، ويوتيوب بيحط نص مع الرابط.
void main() {
  test('رابط لوحده بيتقبل', () {
    expect(
      UrlValidator.autoOpenTarget(
        enabled: true,
        text: 'https://youtu.be/nq6kaMYdJhQ',
      ),
      'https://youtu.be/nq6kaMYdJhQ',
    );
  });

  test('نص عادي مابيتقبلش', () {
    expect(UrlValidator.autoOpenTarget(enabled: true, text: 'كلام عادي'), isNull);
    expect(UrlValidator.autoOpenTarget(enabled: false, text: 'https://youtu.be/x'), isNull);
  });

  test('الحافظة اللي فيها عنوان ورابط: الرابط بيتطلّع منها', () {
    // ده اللي يوتيوب بيحطه في الحافظة لما تدوس «نسخ الرابط».
    const shared = 'شوف الفيديو ده: https://youtu.be/nq6kaMYdJhQ';
    final url = firstUrlIn(shared);
    expect(url, 'https://youtu.be/nq6kaMYdJhQ');
    expect(UrlValidator.autoOpenTarget(enabled: true, text: url), url);
  });

  test('نص فيه مسافة من غير رابط: مفيش رابط يتطلّع', () {
    expect(firstUrlIn('كلام عادي من غير رابط'), isNull);
  });
}
