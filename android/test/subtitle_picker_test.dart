import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';

SubtitleTrack track(
  String code, {
  String name = '',
  bool auto = false,
  String? url = 'https://example.test/vtt',
}) =>
    SubtitleTrack(code: code, name: name, auto: auto, url: url);

void main() {
  group('اختيار الترجمة بره المشغّل', () {
    test('اللي ليها رابط الأول، واللي مالهاش رابط بتفضل في القايمة', () {
      // **تغيير مقصود:** الفلتر القديم كان بيرجّع اللي ليها رابط بس، وده
      // اللي خلّى ١١ لغة تبقى صف واحد (تراكات المحرك بلا رابط). المحرك
      // بينزّل اللغة بكودها، فالصف شغّال.
      final out = pickerSubtitleTracks(<SubtitleTrack>[
        track('ar', name: 'العربية'),
        track('en', name: 'English', url: null),
        track('fr', name: 'Français', url: '  '),
      ]);
      expect(out.map((t) => t.code), <String>['ar', 'en', 'fr']);
    });

    test('دردشة البث المباشر مش ترجمة', () {
      final out = pickerSubtitleTracks(<SubtitleTrack>[
        track('live_chat', name: 'Live chat'),
        track('ar', name: 'العربية'),
      ]);
      expect(out.map((t) => t.code), <String>['ar']);
    });

    test('المرفوعة بتغلب التلقائية لنفس اللغة', () {
      final out = pickerSubtitleTracks(<SubtitleTrack>[
        track('ar', name: 'العربية', auto: true),
        track('ar', name: 'العربية'),
      ]);
      expect(out.length, 1);
      expect(out.single.auto, isFalse);
    });

    test('الاسم بيبقى لغة مفهومة مش كود مركّب', () {
      expect(pickerTrackLabel(track('ar-en-GB', name: 'ar-en-GB')), 'العربية');
      expect(pickerTrackLabel(track('en', name: 'English')), 'English');
      expect(pickerTrackLabel(track('fr', name: '')), 'Français');
      // التلقائية بتتقال، مش بتتخبّى.
      expect(pickerTrackLabel(track('ar', name: 'العربية', auto: true)), 'العربية · تلقائية');
    });

    test('مفيش توليد طلب مترجَم من الاختيار', () {
      // الدالة بتاخد الموجود بس: مفيش تركة بـtranslateTo بيتولد هنا.
      final out = pickerSubtitleTracks(<SubtitleTrack>[track('ar', name: 'العربية')]);
      expect(out.every((t) => t.translateTo == null), isTrue);
    });
  });
}
