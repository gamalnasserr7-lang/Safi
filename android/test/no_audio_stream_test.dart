import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/ytdlp_service.dart';

void main() {
  test('فيديو من غير صوت: رسالة بتقول يعمل إيه', () {
    final message = mergedDownloadMessage('NO_AUDIO_STREAM');
    expect(message.contains('من غير صوت'), isTrue);
    expect(message.contains('جودة تانية'), isTrue);
    // ومش نفس الجملة العامة: الكود ده له طريق واضح.
    expect(message, isNot(mergedDownloadMessage('OTHER')));
  });
}
