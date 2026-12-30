import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/home_screen.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// الدوسة على «يوتيوب» (التبويب أو شريحة الموقع) لازم تحط المؤشر في خانة
/// البحث فعلًا. الباج اللي على الجهاز كان إن النود مش مربوط بالحقل، فالنداء
/// بيروح على حاجة مش موجودة والدوسة تبقى من غير أثر.
Future<void> _pumpHome(
  WidgetTester tester, {
  required FocusNode focus,
  void Function(String)? onOpenSite,
  VoidCallback? onYoutubeTab,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: HomeScreen(
          clipboardOffer: null,
          onUseClipboard: () {},
          onDismissClipboard: () {},
          media: null,
          probing: false,
          error: null,
          onUrlChanged: (_) {},
          onFetch: (_) {},
          onStartDownload: (_, _, _, {embedSubtitle = false, hardSubtitle = false}) {},
          folder: 'Safi',
          folders: SaveFolders.fallback,
          onFolderTap: () {},
          onOpenDownloads: () {},
          isDemo: false,
          onOpenSite: onOpenSite ?? (_) {},
          onAudioMode: () {},
          onOpenBrowser: () {},
          onSearch: () {},
          onYoutubeTab: onYoutubeTab ?? () => focus.requestFocus(),
          searchFocus: focus,
          searching: false,
          searchResults: const <SearchResult>[],
          onPickResult: (_) {},
          onDownloadResult: (_) {},
          onLoadMore: () {},
          onOpenYoutube: () {},
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('تبويب يوتيوب بيحط المؤشر في خانة البحث', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var taps = 0;
    await _pumpHome(tester, focus: focus, onYoutubeTab: () {
      taps++;
      focus.requestFocus();
    });

    expect(focus.hasFocus, isFalse);
    await tester.tap(find.text('YouTube').first);
    await tester.pump();

    expect(taps, 1);
    expect(focus.hasFocus, isTrue);
    // والمؤشر مربوط بالـTextField فعلًا: الكيبورد بيتفتح.
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('شريحة يوتيوب في عرض المواقع بتروح لنفس البحث مش للمتصفح', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final opened = <String>[];
    await _pumpHome(
      tester,
      focus: focus,
      onOpenSite: opened.add,
      onYoutubeTab: () {},
    );

    // الشريحة بتبعت عنوان يوتيوب للراوتنج، والراوتنج بيحوّله للبحث.
    await tester.tap(find.text('YouTube').last);
    await tester.pump();
    expect(opened.length, 1);
    expect(opened.single.contains('youtube'), isTrue);
  });

  testWidgets('الحقل بيرجع للشاشة لو المستخدم كان نازل تحت', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await _pumpHome(tester, focus: focus);

    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -600));
    await tester.pumpAndSettle();

    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    // الحقل ظاهر تاني بعد ما رجع له.
    final field = tester.getRect(find.byType(TextField));
    expect(field.top, greaterThanOrEqualTo(0));
  });
}
