import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safi_app/app.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/youtube_screen.dart';

/// اللصق/المشاركة بتبدأ من الأول: شاشة يوتيوب المفتوحة بتتقفل، والرابط
/// الجديد بياخد المكان.
void main() {
  testWidgets('مشاركة رابط وشاشة يوتيوب مفتوحة: الشاشة بتتقفل والرابط بيتحط',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in <String>['safi/ytdlp', 'safi/ytdlp/progress', 'safi/share', 'safi/admin']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => null);
    }
    addTearDown(() {
      for (final name in <String>['safi/ytdlp', 'safi/ytdlp/progress', 'safi/share', 'safi/admin']) {
        messenger.setMockMethodCallHandler(MethodChannel(name), null);
      }
    });

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const SafiApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('يلا نبدأ'));
    await tester.pumpAndSettle();

    // نفتح شاشة يوتيوب من الـNavigator نفسه: كارت اليوتيوب اتشال من الرئيسية،
    // والاختبار هنا بيخص إغلاق أي شاشة مفتوحة لما رابط يتشارك.
    final nav = SafiApp.navigatorKey.currentState;
    expect(nav, isNotNull);
    nav!.push(
      MaterialPageRoute<void>(
        builder: (_) => YoutubeScreen(
          fetchPlaylist: (url, limit) async =>
              const PlaylistInfo(title: '', items: <PlaylistItem>[]),
          searchVideos: (query, limit) async => const <SearchResult>[],
          onDownload: (items) async => const <DownloadItem>[],
          batch: const <DownloadItem>[],
          tick: ValueNotifier<int>(0),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(YoutubeScreen), findsOneWidget);

    // مشاركة رابط من تطبيق تاني والتطبيق شغّال.
    await messenger.handlePlatformMessage(
      'safi/share',
      const StandardMethodCodec()
          .encodeMethodCall(const MethodCall('shared', 'https://youtu.be/nq6kaMYdJhQ')),
      (_) {},
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    // الشاشة القديمة اتقفلت خلاص، والرابط بقى هو اللي في شريط البحث.
    expect(find.byType(YoutubeScreen), findsNothing);
    final field = tester.widgetList<EditableText>(find.byType(EditableText))
        .map((e) => e.controller.text)
        .join(' | ');
    expect(field, contains('https://youtu.be/nq6kaMYdJhQ'));
  });
}
