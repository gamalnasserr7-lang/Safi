import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/admin_screen.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// صفحة الأدمن: التقرير لازم يبان ويتشارك من زرار واحد، وفيه المرحلة
/// والتوقيت حتى لو الفحص لسه معلّق.
void main() {
  Widget host({String stage = 'probe: starting', String timings = 'started 15:20:11 host=youtube.com'}) {
    return MaterialApp(
      home: AdminScreen(
        diagnosticsOverride: Diagnostics(
          ytdlp: '2026.10.21',
          ffmpegBinary: true,
          ffmpegDir: true,
          ffmpegBinList: 'ffmpeg',
          freeBytes: 123456,
          stagingPath: '/tmp/staging',
          lastStage: stage,
          lastSelector: '137+140',
          lastError: '',
          probeTimings: timings,
          prepareTimings: 'request 0ms | engine 820ms | extract 3100ms | format 6400ms | ready 6650ms',
          report: '',
        ),
        historyOverride: const <DiagRecord>[],
      ),
    );
  }

  testWidgets('زرار «ابعت التقرير» ظاهر فوق', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    expect(find.text('ابعت التقرير'), findsOneWidget);
    // والاختيارات القديمة لسه موجودة تحته.
    expect(find.text('انسخ التقرير'), findsOneWidget);
  });

  testWidgets('المرحلة وتوقيت آخر فحص بيبانوا في الشاشة', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    expect(find.textContaining('probe: starting'), findsOneWidget);
    expect(find.textContaining('started 15:20:11'), findsOneWidget);
    // خط زمني للتجهيز: المراحل بالأرقام.
    expect(find.textContaining('engine 820ms'), findsOneWidget);
  });
}
