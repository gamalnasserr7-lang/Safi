import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/browser_policy.dart';
import 'package:safi_app/services/browser_sites.dart';
import 'package:safi_app/widgets/site_row.dart';

void main() {
  group('جدول المواقع', () {
    test('كل شريحة ليها عنوان https واسم', () {
      expect(browserSites, isNotEmpty);
      for (final site in browserSites) {
        expect(site.url.startsWith('https://'), isTrue, reason: site.name);
        expect(site.name.trim(), isNotEmpty);
        expect(Uri.tryParse(site.url)?.host, isNotEmpty, reason: site.name);
      }
    });

    test('مفيش عنوانين متكررين ولا اسمين متكررين', () {
      final urls = browserSites.map((site) => site.url).toSet();
      final names = browserSites.map((site) => site.name).toSet();
      expect(urls.length, browserSites.length);
      expect(names.length, browserSites.length);
    });

    test('الشرائح الأربعة اللي طلبها بتفتح مواقعها', () {
      String urlOf(String name) => browserSites.firstWhere((site) => site.name == name).url;
      expect(urlOf('YouTube'), youtubeBrowserHome);
      expect(Uri.parse(urlOf('YouTube')).host, 'm.youtube.com');
      expect(Uri.parse(urlOf('Facebook')).host, 'm.facebook.com');
      expect(Uri.parse(urlOf('TikTok')).host, 'www.tiktok.com');
      expect(Uri.parse(urlOf('Instagram')).host, 'www.instagram.com');
    });

    test('كل عنوان في الجدول بيعدّي سياسة المتصفح، ما عدا يوتيوب', () {
      for (final site in browserSites) {
        // يوتيوب مابيفتحش صفحته الرئيسية: الشرائح بتفتح لوحة بحث بدل العنوان.
        if (site.name == 'YouTube') {
          expect(BrowserPolicy.decide(site.url), BrowserNavDecision.ignore);
          continue;
        }
        expect(BrowserPolicy.decide(site.url), BrowserNavDecision.follow, reason: site.name);
      }
    });

    test('اسم الشريط بييجي من نفس الجدول', () {
      expect(siteTitleFor(youtubeBrowserHome), 'YouTube');
      expect(siteTitleFor('https://m.facebook.com/'), 'Facebook');
      // عنوان مش في الجدول: المتصفح عنوانه «المزيد» مش يوتيوب.
      expect(siteTitleFor('https://example.com/'), moreChipLabel);
      expect(siteTitleFor(null), moreChipLabel);
    });
  });

  testWidgets('شريحة فيسبوك بتفتح عنوانها من الجدول', (tester) async {
    // شاشة واسعة عشان كل الشرائح تبان من غير سكرول.
    tester.view.physicalSize = const Size(1400, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? opened;
    var more = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SiteRow(onOpen: (url) => opened = url, onMore: () => more++),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Facebook'));
    await tester.pump();
    expect(opened, 'https://m.facebook.com/');
    expect(more, 0);

    // «المزيد» لسه موجود في آخر الصف وبيعمل اللي بيعمله.
    await tester.tap(find.text(moreChipLabel));
    await tester.pump();
    expect(more, 1);
  });

  testWidgets('كل شريحة موقع بتبعت عنوانها للفتح جوّه التطبيق', (tester) async {
    final opened = <String>[];
    tester.view.physicalSize = const Size(1600, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: SiteRow(onOpen: opened.add, onMore: () {})),
        ),
      ),
    );

    for (final site in browserSites) {
      await tester.tap(find.text(site.name));
      await tester.pump();
    }
    expect(opened, browserSites.map((site) => site.url).toList());
    // يوتيوب بالذات: عنوان الموبايل، ومش خارج التطبيق.
    expect(opened.first, youtubeBrowserHome);
  });
}
