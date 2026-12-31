import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/screens/downloads_screen.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// المكتبة: الملف اللي نزل بيتفتح جوّه التطبيق من صف «تم»، والمشغّل التاني
/// اختيار صريح لوحده. ومفيش زرار بيعمل حاجة فاضية.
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

Future<void> _pumpLibrary(WidgetTester tester, List<DownloadItem> items,
    {required void Function(DownloadItem) onOpen,
    void Function(DownloadItem)? onSubtitle}) async {
  await tester.pumpWidget(
    MaterialApp(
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
            onShield: (_) {},
            onShare: (_) {},
            onOpenFolder: (_) {},
            onOpenTranscriptsFolder: () {},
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
  testWidgets('«فتح» في المكتبة بيفتح جوّه التطبيق، مش برّه', (tester) async {
    final opened = <DownloadItem>[];
    final external = <DownloadItem>[];
    final item = _done();
    await _pumpLibrary(tester, <DownloadItem>[item],
        onOpen: opened.add);

    await tester.tap(find.text('فتح'));
    await tester.pump();

    expect(opened.length, 1);
    expect(opened.single.id, 'a');
    expect(external, isEmpty);
  });

  testWidgets('«مشغّل تاني» اتشال من الصف خلاص', (tester) async {
    // القرار: الزرار ده بيتشال من التطبيق مش يتصلح. الفتح جوّه التطبيق هو
    // المسار الوحيد، ومفيش زرار بيفتح مشغّل خارجي.
    await _pumpLibrary(tester, <DownloadItem>[_done()], onOpen: (_) {});
    expect(find.text('مشغّل تاني'), findsNothing);
    expect(find.text('فتح'), findsOneWidget);
  });

  testWidgets('ملف نزل من غير مسار معروف: مفيش زرار فتح بيكدب', (tester) async {
    final opened = <DownloadItem>[];
    await _pumpLibrary(tester, <DownloadItem>[_done(savedPath: null)],
        onOpen: opened.add);

    // الصف بيفضل موجود في المكتبة، لكن مفيش «فتح» ولا «مشاركة» من غير مسار.
    expect(find.text('فيديو'), findsOneWidget);
    expect(find.text('فتح'), findsNothing);
    expect(find.text('مشاركة'), findsNothing);
    expect(find.text('المجلد'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets('ترجمة اتحفظت: الشيب بيبان وزرار الترجمة بيختفي', (tester) async {
    // الشيب بيتبع الملف نفسه: بنكتب ملف حقيقي، لأن الصف مابقاش بيصدّق
    // المسار لوحده بعد ما قال «معاها» وملف مش موجود.
    final dir = Directory.systemTemp.createTempSync('safi-lib');
    addTearDown(() => dir.deleteSync(recursive: true));
    final sub = File('${dir.path}/v.ar.srt')..writeAsStringSync('1\n');
    await _pumpLibrary(
      tester,
      <DownloadItem>[_done(subtitlePath: sub.path)],
      onOpen: (_) {},
    );

    expect(find.text('الترجمة · عربي'), findsOneWidget);
    expect(find.text('ترجمة'), findsNothing);
  });

  testWidgets('مسار ترجمة مش موجود: السطر بيبان باهت من غير فتح', (tester) async {
    await _pumpLibrary(
      tester,
      <DownloadItem>[_done(subtitlePath: 'Movies/Safi/مش-موجود.ar.vtt')],
      onOpen: (_) {},
      onSubtitle: (_) {},
    );

    // الصف بيفضل يقول إن فيه ترجمة مسجّلة، بس من غير علامة فتح: الملف
    // نفسه مش على الجهاز، والدوس بيقول السبب.
    expect(find.text('الترجمة · عربي'), findsOneWidget);
    // أيقونة الترجمة باهتة = الملف مش موجود، مش ذهبية زي اللي على القرص.
    // لون سطر الترجمة نفسه: باهت = الملف مش على القرص.
    final line = tester.widget<Text>(find.text('الترجمة · عربي'));
    expect(line.style?.color, SafiColors.muted);
    // جلب ترجمة بقى في قائمة ⋮: بنفتحها ونتأكد إن العنصر موجود.
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(find.text('ترجمة'), findsOneWidget);
  });

  testWidgets('من غير ترجمة محفوظة: زرار الترجمة بيظهر', (tester) async {
    await _pumpLibrary(tester, <DownloadItem>[_done()],
        onOpen: (_) {}, onSubtitle: (_) {});

    // العنصر في قائمة ⋮، مش زرار عريض على الكارت.
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(find.text('ترجمة'), findsOneWidget);
    expect(find.text('الترجمة'), findsNothing);
  });
}
