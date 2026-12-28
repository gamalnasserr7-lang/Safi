import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// الشيت ممنوع يقعد على هياكل فاضية للأبد: لو الجودات ماجتش، بيقول حاجة.
void main() {
  MediaInfo media() => const MediaInfo(
        title: 'فيديو',
        uploader: 'قناة',
        source: 'youtube',
        durationSeconds: 60,
      );

  Future<void> open(WidgetTester tester, {required bool loading}) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: media(),
                    folder: 'Safi',
                    folders: SaveFolders.fallback,
                    loading: loading,
                    onStart: (option, extras, subtitle, {embedSubtitle = false}) {},
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    // إطارين بس: pumpAndSettle بيمشي بالوقت لحد ما مؤقت الـ٤٥ ثانية يضرب.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('الانتظار الطويل بيقفل بهياكل ويقول جملة مفهومة', (tester) async {
    await open(tester, loading: true);
    // لسه بانتظار: مفيش سطر فشل.
    expect(find.text('خد وقت أطول من المعتاد. جرّب تاني بعد شوية.'), findsNothing);
    // بعد السقف: السطر بيظهر ومفيش ادعاء إن الفيديو مالوش جودات.
    await tester.pump(const Duration(seconds: 46));
    expect(find.text('خد وقت أطول من المعتاد. جرّب تاني بعد شوية.'), findsOneWidget);
    expect(find.text('مفيش فيديو للرابط ده، جرّب تبويب الصوت.'), findsNothing);
  });

  testWidgets('شيت مش في حالة انتظار: مفيش سطر مهلة', (tester) async {
    await open(tester, loading: false);
    await tester.pump(const Duration(seconds: 46));
    expect(find.text('خد وقت أطول من المعتاد. جرّب تاني بعد شوية.'), findsNothing);
  });
}
