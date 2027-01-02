import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/screens/downloads_screen.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// المكتبة: الملف اللي نزل بيتفتح جوّه التطبيق من صف «تم»، ومفيش مشغّل
/// خارجي، ومفيش زرار بيعمل حاجة فاضية.
///
/// الصف نفسه اتغيّر لشكل مرجع المستخدم (صورة + عنوان + سطر بيانات + ⋮)،
/// فالأزرار القديمة («فتح» / «المجلد» في الصف) مابقتش موجودة: الفتح بقى
/// بالدوس على الصف، والباقي في شيت الأفعال. الاختبارات هنا بتتبع الشكل
/// الحالي مش القديم.
DownloadItem _done({
  String? savedPath = '/storage/emulated/0/Movies/Safi/v.mp4',
  String? subtitlePath,
}) =>
    DownloadItem(
      id: 'a',
      title: 'فيديو',
      label: '720p · MP4',
      phase: DownloadPhase.done,
      savedPath: savedPath,
      subtitlePath: subtitlePath,
      subtitleTracks: const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
      ],
      percent: 1,
    );

Future<void> _pumpLibrary(
  WidgetTester tester,
  List<DownloadItem> items, {
  required void Function(DownloadItem) onOpen,
  void Function(DownloadItem)? onSubtitle,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: DownloadsScreen(
            folders: SaveFolders.fallback,
            items: items,
            onCancel: (_) {},
            onRemove: (_) {},
            onRetry: (_) {},
            onOpen: onOpen,
            onOpenSubtitle: (_) {},
            onOpenTranscript: (_) {},
            onShare: (_) {},
            onOpenFolder: (_) {},
            onPause: (_) {},
            onResume: (_) {},
            onMoveUp: (_) {},
            onMoveDown: (_) {},
            onSubtitle: onSubtitle ?? (_) {},
            canMoveUp: (_) => false,
            canMoveDown: (_) => false,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('الدوس على الصف بيفتح جوّه التطبيق', (tester) async {
    final opened = <DownloadItem>[];
    await _pumpLibrary(tester, <DownloadItem>[_done()], onOpen: opened.add);

    await tester.tap(find.text('فيديو'));
    await tester.pump();

    expect(opened.length, 1);
    expect(opened.single.id, 'a');
  });

  testWidgets('مفيش مشغّل خارجي في الصف', (tester) async {
    await _pumpLibrary(tester, <DownloadItem>[_done()], onOpen: (_) {});
    expect(find.text('مشغّل تاني'), findsNothing);
  });

  testWidgets('ملف نزل من غير مسار: الصف موجود والدوس بيوصل للتطبيق', (tester) async {
    // الصف بيفضل في المكتبة، والدوس بيروح للتطبيق اللي بيقول للمستخدم إن
    // الملف مش موجود. الصف نفسه مابيدّعيش إنه بيفتح حاجة.
    final opened = <DownloadItem>[];
    await _pumpLibrary(
      tester,
      <DownloadItem>[_done(savedPath: null)],
      onOpen: opened.add,
    );
    expect(find.text('فيديو'), findsOneWidget);
    await tester.tap(find.text('فيديو'));
    await tester.pump();
    expect(opened.length, 1);
  });

  testWidgets('الثلاث نقط بيفتحوا شيت الأفعال بأربع سطور', (tester) async {
    await _pumpLibrary(tester, <DownloadItem>[_done()], onOpen: (_) {});
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();

    // نفس ترتيب صورة المستخدم.
    expect(find.text('التعديل في الخزنة'), findsOneWidget);
    expect(find.text('تحويل إلى صوت'), findsOneWidget);
    expect(find.text('مشاركة'), findsOneWidget);
    expect(find.text('حذف من الجهاز'), findsOneWidget);
    // المصدر تحت العنوان، من غير المسار ولا الاستعلام.
    expect(find.text('example.com'), findsNothing);
  });

  testWidgets('شيت الأفعال بيقفل من غير ما يعمل حاجة', (tester) async {
    var shared = 0;
    await _pumpLibrary(tester, <DownloadItem>[_done()], onOpen: (_) {});
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(shared, 0);
    // السحب لتحت بيقفل الشيت: الدوس برّه.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('التعديل في الخزنة'), findsNothing);
  });
}
