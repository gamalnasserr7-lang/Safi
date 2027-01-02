import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/player_logic.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/player_controls.dart';

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: child)),
      ),
    );

PlayerControlBar _bar({
  bool playing = true,
  double speed = 1,
  PlayerRepeat repeat = PlayerRepeat.off,
  VolumeState volume = const VolumeState(),
  VideoFit fit = VideoFit.contain,
  VoidCallback? onPlayPause,
  VoidCallback? onSpeed,
  VoidCallback? onRepeat,
  VoidCallback? onMute,
  VoidCallback? onFit,
  VoidCallback? onRotate,
  VoidCallback? onPrev,
  VoidCallback? onNext,
}) => PlayerControlBar(
      playing: playing,
      onPlayPause: onPlayPause ?? () {},
      speed: speed,
      onSpeed: onSpeed ?? () {},
      repeat: repeat,
      onRepeat: onRepeat ?? () {},
      volume: volume,
      onMute: onMute ?? () {},
      fit: fit,
      onFit: onFit ?? () {},
      onRotate: onRotate ?? () {},
      onPrev: onPrev,
      onNext: onNext,
    );

void main() {
  group('الساعات', () {
    testWidgets('الحالية والكلية على الطرفين، وبـh:mm:ss لو عدّت ساعة',
        (tester) async {
      await tester.pumpWidget(_host(PlayerSeekBar(
        position: const Duration(minutes: 2, seconds: 5),
        duration: const Duration(hours: 1, minutes: 3, seconds: 9),
        onSeek: (_) {},
      )));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('player-clock-current'))).data,
        '2:05',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('player-clock-total'))).data,
        '1:03:09',
      );
    });

    testWidgets('السحب بيوري فقاعة الوقت وبيسيب مرة واحدة عند الرفع',
        (tester) async {
      final seeks = <Duration>[];
      await tester.pumpWidget(_host(PlayerSeekBar(
        position: Duration.zero,
        duration: const Duration(minutes: 10),
        onSeek: seeks.add,
      )));
      expect(
        find.byKey(const ValueKey<String>('player-scrub-bubble')),
        findsNothing,
      );

      final slider = find.byType(Slider);
      final box = tester.getRect(slider);
      // نسحب لنص الشريط تقريبًا.
      final gesture = await tester.startGesture(box.centerLeft + const Offset(4, 0));
      await tester.pump();
      await gesture.moveTo(box.center);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('player-scrub-bubble')),
        findsOneWidget,
      );
      await gesture.up();
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('player-scrub-bubble')),
        findsNothing,
      );
      // مرة واحدة بس، والوقت اللي اترفع عليه (مش صفر).
      expect(seeks.length, 1);
      expect(seeks.single.inSeconds, greaterThan(60));
    });
  });

  group('الأزرار', () {
    testWidgets('السرعة والتكرار والصوت والتدوير بيبلّغوا', (tester) async {
      var speed = 0;
      var repeat = 0;
      var mute = 0;
      var rotate = 0;
      await tester.pumpWidget(_host(_bar(
        onSpeed: () => speed++,
        onRepeat: () => repeat++,
        onMute: () => mute++,
        onRotate: () => rotate++,
      )));
      expect(find.text('1X'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('player-speed')));
      await tester.tap(find.byKey(const ValueKey<String>('player-repeat')));
      await tester.tap(find.byKey(const ValueKey<String>('player-mute')));
      await tester.tap(find.byKey(const ValueKey<String>('player-rotate')));
      await tester.pump();
      expect(<int>[speed, repeat, mute, rotate], <int>[1, 1, 1, 1]);
    });

    testWidgets('التكرار بيعرض حالته، والكتم بيغيّر الأيقونة', (tester) async {
      await tester.pumpWidget(_host(_bar(
        repeat: PlayerRepeat.one,
        volume: const VolumeState(level: 0.4, muted: true),
        speed: 1.5,
      )));
      expect(find.text('1'), findsOneWidget);
      expect(find.byIcon(Icons.repeat_one_rounded), findsOneWidget);
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
      expect(find.text('1.5X'), findsOneWidget);
    });

    testWidgets('السابق/التالي بيتقفلوا على الحد', (tester) async {
      await tester.pumpWidget(_host(_bar()));
      // الزرار بقى InkWell جوه دايرة (مساحة لمس ٤٨) بدل IconButton.
      final prev = tester.widget<InkWell>(
        find.byKey(const ValueKey<String>('player-prev')),
      );
      final next = tester.widget<InkWell>(
        find.byKey(const ValueKey<String>('player-next')),
      );
      expect(prev.onTap, isNull);
      expect(next.onTap, isNull);
    });

    testWidgets('السابق/التالي بيدوسوا لما فيه مكان', (tester) async {
      var prev = 0;
      var next = 0;
      await tester.pumpWidget(_host(_bar(
        onPrev: () => prev++,
        onNext: () => next++,
      )));
      await tester.tap(find.byKey(const ValueKey<String>('player-prev')));
      await tester.tap(find.byKey(const ValueKey<String>('player-next')));
      await tester.pump();
      expect(prev, 1);
      expect(next, 1);
    });

    testWidgets('زرار السماعة بيعرض الحالة وبيقلبها', (tester) async {
      var toggles = 0;
      await tester.pumpWidget(_host(PlayerControlBar(
        playing: true,
        onPlayPause: () {},
        speed: 1,
        onSpeed: () {},
        repeat: PlayerRepeat.off,
        onRepeat: () {},
        volume: const VolumeState(),
        onMute: () {},
        fit: VideoFit.contain,
        onFit: () {},
        backgroundAudio: false,
        onBackgroundAudio: () => toggles++,
      )));
      expect(find.byIcon(Icons.headphones_outlined), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('player-bg-audio')));
      await tester.pump();
      expect(toggles, 1);

      // مفتوح: أيقونة مليانة ولون ذهبي.
      await tester.pumpWidget(_host(PlayerControlBar(
        playing: true,
        onPlayPause: () {},
        speed: 1,
        onSpeed: () {},
        repeat: PlayerRepeat.off,
        onRepeat: () {},
        volume: const VolumeState(),
        onMute: () {},
        fit: VideoFit.contain,
        onFit: () {},
        backgroundAudio: true,
        onBackgroundAudio: () {},
      )));
      expect(find.byIcon(Icons.headphones_rounded), findsOneWidget);
    });

    testWidgets('زرار التشغيل بيقول الحالة', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_host(_bar(playing: false, onPlayPause: () => taps++)));
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('player-play')));
      await tester.pump();
      expect(taps, 1);
    });
  });
}