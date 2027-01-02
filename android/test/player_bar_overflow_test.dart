import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/screens/player_screen.dart';
import 'package:safi_app/theme/app_theme.dart';

/// شريط المشغّل على أضيق شاشة شائعة وبأكبر تكبير نص.
///
/// 360dp عرض و1.6 تكبير: أقل حاجة بتتكسر فيها الصفوف. أي overflow هنا
/// بيطلع استثناء في الاختبار، مش تحذير في اللوج بس.
Widget host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: child),
    );

Widget player({double speed = 1.25}) => PlayerView(
      title: 'عنوان طويل شوية للفيديو عشان السطر يتكسر',
      ready: true,
      position: const Duration(minutes: 3, seconds: 12),
      duration: const Duration(minutes: 12, seconds: 40),
      playing: true,
      quality: '1080p',
      cueText: 'سطر ترجمة طويل شوية بيتكسر على أكتر من سطر عشان نتأكد إن الكابشن '
          'مش بيتخبّى ولا بيعمل overflow على الشاشة الصغيرة.',
      trackLabel: 'العربية',
      hasTracks: true,
      speed: speed,
      queueLength: 3,
      onPlayPause: () {},
      onSeek: (_) {},
      onPickTracks: () {},
      onRetryTrack: () {},
      onClose: () {},
      onSpeed: () {},
      onFit: () {},
      onRotate: () {},
      onPrev: () {},
      onNext: () {},
      onQueue: () {},
    );

void main() {
  testWidgets('مفيش overflow على 360dp بتكبير 1.6 (طولي وأفقي)', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final size in <Size>[
      const Size(360, 640),
      const Size(640, 360),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(host(player()));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.takeException(),
        isNull,
        reason: 'overflow على ${size.width.toInt()}×${size.height.toInt()}',
      );
      // الكابشن ظاهر، مش متخبّي مع الشريط.
      expect(find.textContaining('سطر ترجمة طويل'), findsWidgets);
    }
  });
}
