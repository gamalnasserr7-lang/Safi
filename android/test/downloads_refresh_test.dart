import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/downloads_screen.dart';
import 'package:safi_app/services/ytdlp_service.dart';

DownloadItem _done(
  String id,
  String title, {
  bool audio = false,
  String? thumb,
  String label = '1080p · MP4',
}) =>
    DownloadItem(
      id: id,
      title: title,
      label: label,
      phase: DownloadPhase.done,
      percent: 100,
      durationSeconds: 125,
      kind: audio ? FormatKind.audio : FormatKind.video,
      isAudio: audio,
      expectedBytes: 48 * 1024 * 1024,
      savedPath: '/storage/emulated/0/Download/Safi/$title',
      thumbnailUrl: thumb,
    );

Widget _app(List<DownloadItem> items) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: DownloadsScreen(
            folders: SaveFolders.fallback,
            items: items,
            onCancel: (_) {},
            onRemove: (_) {},
            onRetry: (_) {},
            onOpen: (_) {},
            onOpenSubtitle: (_) {},
            onOpenTranscript: (_) {},
            onExportPdf: (_) {},
            onShare: (_) {},
            onOpenFolder: (_) {},
            onPause: (_) {},
            onResume: (_) {},
            onMoveUp: (_) {},
            onMoveDown: (_) {},
            onSubtitle: (_) {},
            canMoveUp: (_) => false,
            canMoveDown: (_) => false,
          ),
        ),
      ),
    );

/// نبضة واحدة كفاية: مفيش أنيميشن مستنياه في الصف المنزّل، ومفيش
/// pumpAndSettle عشان أي مؤشر شغّال مابيعلّقش الشاشة في الاختبار.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  test('رابط الصورة بيتحفظ مع العنصر وبيرجع بعد إعادة التشغيل', () {
    final item = _done('v9', 'فيديو', thumb: 'https://example.com/t.jpg');
    final restored = DownloadItem.fromJson(item.toJson());
    expect(restored.thumbnailUrl, 'https://example.com/t.jpg');
    // عنصر قديم من غير الحقل: null، مش سلسلة فاضية.
    final old = DownloadItem(id: 'o', title: 't', label: 'l', phase: DownloadPhase.done);
    expect(DownloadItem.fromJson(old.toJson()).thumbnailUrl, isNull);
  });

  testWidgets('تصفية النوع: فيديو فقط وصوت فقط', (tester) async {
    await tester.pumpWidget(_app(<DownloadItem>[
      _done('v1', 'قهوة الصباح'),
      _done('a1', 'بودكاست', audio: true),
    ]));
    await _settle(tester);

    await tester.tap(find.byKey(const ValueKey<String>('downloads-media-filter')));
    await _settle(tester);
    await tester.tap(find.text('صوت فقط'));
    await _settle(tester);

    expect(find.text('بودكاست'), findsOneWidget);
    expect(find.text('قهوة الصباح'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('downloads-media-filter')));
    await _settle(tester);
    await tester.tap(find.text('فيديو فقط'));
    await _settle(tester);

    expect(find.text('قهوة الصباح'), findsOneWidget);
    expect(find.text('بودكاست'), findsNothing);
  });

  testWidgets('مفيش ملفات من النوع ده: سطر واحد وزرار يرجّع القايمة',
      (tester) async {
    await tester.pumpWidget(_app(<DownloadItem>[_done('v1', 'قهوة الصباح')]));
    await _settle(tester);

    await tester.tap(find.byKey(const ValueKey<String>('downloads-media-filter')));
    await _settle(tester);
    await tester.tap(find.text('صوت فقط'));
    await _settle(tester);

    expect(find.text('مفيش ملفات صوتية لسه'), findsOneWidget);
    await tester.tap(find.text('إلغاء التصفية'));
    await _settle(tester);
    expect(find.text('قهوة الصباح'), findsOneWidget);
  });

  testWidgets('بحث مفيش عليه نتيجة: زرار «عرض الكل» بيرجّع كل حاجة',
      (tester) async {
    await tester.pumpWidget(_app(<DownloadItem>[
      _done('v1', 'قهوة الصباح'),
      _done('v2', 'رحلة البحر'),
    ]));
    await _settle(tester);

    // البحث بيفتح من العدسة، مش واقف على الشاشة.
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('downloads-search-open')));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'قهوة');
    await _settle(tester);
    expect(find.text('رحلة البحر'), findsNothing);
    expect(find.text('قهوة الصباح'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'مفيش');
    await _settle(tester);
    expect(find.textContaining('مفيش نتايج'), findsOneWidget);

    await tester.tap(find.text('عرض الكل'));
    await _settle(tester);
    expect(find.text('قهوة الصباح'), findsOneWidget);
    expect(find.text('رحلة البحر'), findsOneWidget);
  });
}
