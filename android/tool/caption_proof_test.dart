import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/screens/player_screen.dart';
import 'package:safi_app/services/caption_overlay.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/theme/app_theme.dart';

/// إثبات بصري ورقمي لحاجتين:
///   ١) صور الكابشن المدوّر اللي الإظهار بيركّبها (بالكود اللي على الجهاز).
///   ٢) مكان الترجمة جوه المشغّل: ١٠.٥٪ من ارتفاع إطار الفيديو.
///
/// التشغيل:
///   TMPDIR=/workspace/ftmp flutter test tool/caption_proof_test.dart \
///     --concurrency=1 --name "<اسم الاختبار>"
const String previewsDir = '/downloads/previews';
final GlobalKey shotKey = GlobalKey();

void main() {
  setUpAll(() async {
    final arabic = FontLoader('Noto Sans Arabic')
      ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-SemiBold.ttf'));
    await arabic.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        File(
          '/tmp/flutter/bin/cache/artifacts/material_fonts/'
          'MaterialIcons-Regular.otf',
        ).readAsBytes().then((bytes) => ByteData.view(bytes.buffer)),
      );
    await icons.load();
    final latin = FontLoader('Roboto')
      ..addFont(
        File(
          '/tmp/flutter/bin/cache/artifacts/material_fonts/'
          'Roboto-Regular.ttf',
        ).readAsBytes().then((bytes) => ByteData.view(bytes.buffer)),
      );
    await latin.load();
  });

  testWidgets('caption overlay pngs', (tester) async {
    final cues = <Cue>[
      const Cue(
        start: Duration.zero,
        end: Duration(seconds: 3),
        text: 'لا أشعر بالراحة',
      ),
      const Cue(
        start: Duration(seconds: 3),
        end: Duration(seconds: 6),
        text: 'سطر أول طويل شوية عشان نشوف الالتفاف، '
            'والسطر التاني بيكمّل الكلام لحد آخره',
      ),
    ];
    for (final size in <List<int>>[
      <int>[1920, 1080],
      <int>[1080, 1920],
    ]) {
      final width = size[0];
      final height = size[1];
      final dir = Directory('/tmp/captionproof/${width}x$height');
      // الرسم والترميز عمليات حقيقية (dart:ui)، ولازم تقع في runAsync:
      // جوه ساعة الاختبار الوهمية بتفضل معلّقة للأبد.
      final overlay = await tester.runAsync(
        () => buildCaptionOverlay(
          cues: cues,
          width: width,
          height: height,
          dirPath: dir.path,
        ),
      );
      expect(overlay, isNotNull);
      // ignore: avoid_print
      print(
        'CAPTION ${width}x$height list=${overlay!.listPath} '
        'frames=${overlay.frames} strip=${overlay.stripHeight}',
      );
    }
  });

  testWidgets('player caption pin', (tester) async {
    const size = Size(390, 844);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const aspect = 16 / 9;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Material(
          color: Colors.black,
          child: RepaintBoundary(
            key: shotKey,
            child: PlayerView(
              title: 'حلقة ١٢ — ازاي تذاكر صح',
              quality: '1080p',
              ready: true,
              playing: true,
              position: const Duration(minutes: 3),
              duration: const Duration(minutes: 12),
              cueText: 'الترجمة بتقعد تحت، في نفس مكانها في الفيديو.',
              videoAspect: aspect,
              onPlayPause: () {},
              onSeek: (_) {},
              onPickTracks: () {},
              onRetryTrack: () {},
              onClose: () {},
              video: Center(
                child: AspectRatio(
                  key: const ValueKey<String>('proof-video'),
                  aspectRatio: aspect,
                  child: const ColoredBox(color: Color(0xFF16324F)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final frame = tester.getRect(
      find.byKey(const ValueKey<String>('proof-video')),
    );
    final caption = tester.getRect(
      find.byKey(const ValueKey<String>('player-caption')),
    );
    final ratio = (frame.bottom - caption.bottom) / frame.height;
    // ignore: avoid_print
    print(
      'PIN frame=${frame.top.toStringAsFixed(1)}..'
      '${frame.bottom.toStringAsFixed(1)} h=${frame.height.toStringAsFixed(1)} '
      'captionBottom=${caption.bottom.toStringAsFixed(1)} '
      'ratio=${ratio.toStringAsFixed(4)}',
    );
    expect(ratio, closeTo(kCaptionBottomMargin, 0.005));
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(shotKey),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory(previewsDir).createSync(recursive: true);
      File('$previewsDir/22_player_caption_pin.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}
