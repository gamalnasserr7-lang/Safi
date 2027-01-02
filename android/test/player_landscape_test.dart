import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/screens/player_screen.dart';
import 'package:safi_app/theme/app_theme.dart';

/// الشريط الأفقي: ترتيب العناصر زي المرجع اللي المستخدم باعته، ومؤقّت
/// النوم، وإعلان قطع النت.
///
/// الفحص على وجود العناصر بمفاتيحها مش على الشكل: الشكل بيتشاف بعينه،
/// والاختبار بيثبّت إن العنصر موجود في الوضع الصح ومش موجود في التاني،
/// فماحدش يشيله بالغلط في تعديل جاي.

Widget host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(backgroundColor: Colors.black, body: child),
      ),
    );

PlayerView player({
  bool landscape = true,
  bool buffering = false,
  bool stalled = false,
  Duration? sleepRemaining,
  ValueChanged<Duration?>? onSleepTimer,
}) => PlayerView(
      title: 'الراحة هي سر التعب',
      quality: '360p · MP4',
      ready: true,
      position: const Duration(minutes: 3, seconds: 12),
      duration: const Duration(minutes: 18, seconds: 7),
      playing: true,
      buffering: buffering,
      stalled: stalled,
      landscape: landscape,
      sleepRemaining: sleepRemaining,
      onSleepTimer: onSleepTimer ?? (_) {},
      hasTracks: true,
      trackLabel: 'العربية',
      backgroundAudio: true,
      onBackgroundAudio: () {},
      tapSeekSeconds: 10,
      onTapSeekSeconds: (_) {},
      speed: 1,
      queueLength: 2,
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

Future<void> pumpLandscape(WidgetTester tester, Widget child) async {
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.view.physicalSize = const Size(800, 360);
  tester.view.devicePixelRatio = 1.0;
  await tester.pumpWidget(host(child));
  await tester.pump(const Duration(milliseconds: 50));
}

Finder keyed(String key) => find.byKey(ValueKey<String>(key));

void main() {
  testWidgets('الأفقي: كل عناصر المرجع موجودة', (tester) async {
    await pumpLandscape(tester, player());
    for (final key in <String>[
      'player-overflow',
      'player-cc',
      'player-hd',
      'player-landscape-back',
      'player-speed',
      'player-bg-audio',
      'player-mute',
      'player-rotate',
      'player-sleep-timer',
      'player-clock-current',
      'player-clock-total',
      'player-fit',
      'player-speed-label',
      'player-back-10',
      'player-prev',
      'player-play',
      'player-next',
      'player-forward-10',
      'player-lock-bottom',
    ]) {
      expect(keyed(key), findsOneWidget, reason: 'ناقص: $key');
    }
    // شريحة «لمس» القديمة اتشالت من الشريط الأفقي (مكانها في ⋮).
    expect(keyed('player-tap-seek'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرأسي: مالوش أي تغيير', (tester) async {
    await pumpLandscape(tester, player(landscape: false));
    // الشريط القديم زي ما هو.
    expect(keyed('player-tracks'), findsOneWidget);
    expect(keyed('player-repeat'), findsOneWidget);
    expect(keyed('player-tap-seek'), findsOneWidget);
    expect(keyed('player-lock'), findsOneWidget);
    // وعناصر الأفقي مالهاش وجود.
    expect(keyed('player-overflow'), findsNothing);
    expect(keyed('player-lock-bottom'), findsNothing);
    expect(keyed('player-sleep-timer'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('مؤقّت النوم: بيظهر العدّاد وبيبلّغ عن المدة', (tester) async {
    Duration? picked;
    await pumpLandscape(
      tester,
      player(sleepRemaining: const Duration(minutes: 9, seconds: 30), onSleepTimer: (v) => picked = v),
    );
    expect(keyed('player-sleep-remaining'), findsOneWidget);
    expect(find.text('9:30'), findsWidgets);

    await tester.tap(keyed('player-sleep-timer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('١٠ دقايق'), findsOneWidget);
    await tester.tap(find.text('١٠ دقايق'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(picked, const Duration(minutes: 10));
  });

  testWidgets('مؤقّت النوم مقفول: أيقونة مش عدّاد، والقايمة بتقفله', (tester) async {
    Duration? picked = const Duration(minutes: 5);
    await pumpLandscape(tester, player(onSleepTimer: (v) => picked = v));
    expect(keyed('player-sleep-remaining'), findsNothing);
    await tester.tap(keyed('player-sleep-timer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('مقفول'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(picked, isNull);
  });

  testWidgets('إعلان قطع النت: مخفي مع التخزين العادي، وظاهر لما الاتصال يقطع', (tester) async {
    await pumpLandscape(tester, player(buffering: true));
    expect(keyed('player-offline-notice'), findsNothing);

    await pumpLandscape(tester, player(buffering: true, stalled: true));
    expect(keyed('player-offline-notice'), findsOneWidget);
    expect(find.textContaining('النت قطع'), findsOneWidget);
  });

  testWidgets('زرار القفل تحت بيقفل اللمس ويخفّي الشريط', (tester) async {
    await pumpLandscape(tester, player());
    expect(keyed('player-play'), findsOneWidget);
    await tester.tap(keyed('player-lock-bottom'));
    await tester.pump(const Duration(milliseconds: 50));
    // القفل بيخفي الشريط، وبيسيب زرار القفل بتاع الحافة عشان يتفتح تاني.
    expect(keyed('player-play'), findsNothing);
    expect(keyed('player-lock'), findsOneWidget);
    // ومفيش سرعة ولا تقديم/تأخير وهو مقفول.
    expect(keyed('player-speed'), findsNothing);
    expect(keyed('player-speed-label'), findsNothing);
    expect(keyed('player-back-10'), findsNothing);
    expect(keyed('player-forward-10'), findsNothing);
  });

  testWidgets('‎+١٠ / ‎-١٠ بيقدّموا ويأخروا عشر ثواني', (tester) async {
    final seeks = <Duration>[];
    final view = player();
    await pumpLandscape(
      tester,
      PlayerView(
        title: view.title,
        ready: true,
        position: const Duration(minutes: 1),
        duration: const Duration(minutes: 5),
        playing: true,
        landscape: true,
        speed: 1,
        onPlayPause: () {},
        onSeek: seeks.add,
        onPickTracks: () {},
        onRetryTrack: () {},
        onClose: () {},
        onSpeed: () {},
        onFit: () {},
        onPrev: () {},
        onNext: () {},
      ),
    );
    await tester.tap(keyed('player-forward-10'));
    await tester.pump();
    await tester.tap(keyed('player-back-10'));
    await tester.pump();
    expect(seeks, <Duration>[
      const Duration(minutes: 1, seconds: 10),
      const Duration(seconds: 50),
    ]);
  });

  testWidgets('النافذة المصغّرة: فيديو لوحده، من غير واجهة ولا كابشن', (tester) async {
    await pumpLandscape(
      tester,
      PlayerView(
        title: 'عنوان',
        ready: true,
        position: const Duration(seconds: 5),
        duration: const Duration(minutes: 2),
        playing: true,
        pipActive: true,
        cueText: 'سطر ترجمة',
        landscape: true,
        speed: 1,
        onPlayPause: () {},
        onSeek: (_) {},
        onPickTracks: () {},
        onRetryTrack: () {},
        onClose: () {},
        onSpeed: () {},
        onFit: () {},
        onPrev: () {},
        onNext: () {},
        video: const ColoredBox(
          key: ValueKey<String>('pip-video'),
          color: Colors.black,
        ),
      ),
    );
    // الفيديو موجود…
    expect(keyed('pip-video'), findsOneWidget);
    // …ومفيش أي حاجة من عندنا حواليه.
    for (final key in <String>[
      'player-overflow',
      'player-play',
      'player-lock-bottom',
      'player-sleep-timer',
      'player-caption',
      'player-clock-current',
    ]) {
      expect(keyed(key), findsNothing, reason: 'بان في النافذة: $key');
    }
    expect(find.textContaining('سطر ترجمة'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
