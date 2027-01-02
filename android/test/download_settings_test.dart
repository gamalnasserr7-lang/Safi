import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/download_settings.dart';
import 'package:safi_app/screens/download_settings_screen.dart';
import 'package:safi_app/theme/app_theme.dart';

Widget _host(Widget child) => MaterialApp(theme: buildTheme(), home: child);

void main() {
  group('الموديل', () {
    test('الافتراضي تحميلان معًا', () {
      const settings = DownloadSettings();
      expect(settings.maxConcurrentWifi, 2);
      expect(settings.maxConcurrentMobile, 2);
      // والقيمة اللي المستخدم حفظها بتفضل زي ما هي.
      const custom = DownloadSettings(maxConcurrentWifi: 4, maxConcurrentMobile: 3);
      expect(custom.maxConcurrentWifi, 4);
      expect(custom.maxConcurrentMobile, 3);
    });

    test('الافتراضي: تحميلان على Wi-Fi، تحميلان على الموبايل، بلا حد سرعة', () {
      const settings = DownloadSettings();
      expect(settings.maxConcurrentWifi, 2);
      expect(settings.maxConcurrentMobile, 2);
      expect(settings.speedLimitKbps, 0);
      expect(settings.mobileDataAllowed, isTrue);
      expect(settings.folder, defaultDownloadFolder);
      expect(settings.folder.contains('snaptube'), isFalse);
    });

    test('الملخص بالنص المطلوب، والمفرد مش «1 مهام»', () {
      // الافتراضي بقى ٢ و٢ (زي ما الاختبار اللي فوقه بيتأكد)، والملخص
      // لازم يتبع نفس الافتراضي: كان لسه مكتوب ٥ و١ من قيمة قديمة.
      expect(
        const DownloadSettings().concurrencySummary,
        'Wi-Fi: 2 مهام | بيانات الهاتف المحمول: 2 مهام',
      );
      expect(
        const DownloadSettings(maxConcurrentMobile: 3).concurrencySummary,
        contains('3 مهام'),
      );
    });

    test('الحفظ والقراءة بيرجعوا نفس القيم', () {
      const settings = DownloadSettings(
        maxConcurrentWifi: 2,
        maxConcurrentMobile: 4,
        speedLimitKbps: 2048,
        mobileDataAllowed: false,
        folder: 'Movies/Safi',
      );
      final back = DownloadSettings.fromJson(settings.toJson());
      expect(back.maxConcurrentWifi, 2);
      expect(back.maxConcurrentMobile, 4);
      expect(back.speedLimitKbps, 2048);
      expect(back.mobileDataAllowed, isFalse);
      expect(back.folder, 'Movies/Safi');
    });

    test('قيم غلط أو ناقصة بترجع للافتراضي من غير استثناء', () {
      final back = DownloadSettings.fromJson(<String, dynamic>{
        'maxWifi': 99,
        'maxMobile': -3,
        'speedKbps': 'fast',
        'mobileData': 'yes',
        'folder': '   ',
      });
      expect(back.maxConcurrentWifi, 5, reason: 'clamp ٩٩ لـ٥');
      expect(back.maxConcurrentMobile, 1, reason: 'clamp -٣ لـ١');
      expect(back.speedLimitKbps, 0);
      expect(back.mobileDataAllowed, isTrue);
      expect(back.folder, defaultDownloadFolder);
      expect(DownloadSettings.fromJson(null).maxConcurrentWifi, 2);
    });

    test('حد السرعة بالشكل والبايت', () {
      expect(speedLabelFor(0), 'غير محدود');
      expect(speedLabelFor(500), '500 كيلو/ث');
      expect(speedLabelFor(1024), '1 ميجا/ث');
      expect(speedLabelFor(2048), '2 ميجا/ث');
      expect(speedLabelFor(1536), '1.5 ميجا/ث');
      expect(speedLimitBytesPerSecond(const DownloadSettings(speedLimitKbps: 500)),
          500 * 1024);
      expect(speedLimitBytesPerSecond(const DownloadSettings()), 0);
    });

    test('العدد المسموح والمنع حسب الشبكة', () {
      const settings = DownloadSettings(maxConcurrentWifi: 5, maxConcurrentMobile: 1);
      expect(concurrencyFor(settings, onMobileData: false), 5);
      expect(concurrencyFor(settings, onMobileData: true), 1);
      expect(canDownloadNow(settings, onMobileData: true), isTrue);
      expect(
        canDownloadNow(
          const DownloadSettings(mobileDataAllowed: false),
          onMobileData: true,
        ),
        isFalse,
      );
      expect(
        canDownloadNow(
          const DownloadSettings(mobileDataAllowed: false),
          onMobileData: false,
        ),
        isTrue,
        reason: 'المنع على بيانات الهاتف بس',
      );
    });
  });

  group('الشاشة', () {
    testWidgets('الأربعة ظاهرين بملخصاتهم', (tester) async {
      await tester.pumpWidget(_host(DownloadSettingsScreen(
        settings: const DownloadSettings(),
        onChanged: (_) {},
      )));
      expect(find.text('مسار التنزيل'), findsOneWidget);
      expect(find.text('الحد الأقصى لمهام التنزيل'), findsOneWidget);
      expect(
        find.text('Wi-Fi: 2 مهام | بيانات الهاتف المحمول: 2 مهام'),
        findsOneWidget,
      );
      expect(find.text('حد سرعة التنزيل'), findsOneWidget);
      expect(find.text('غير محدود'), findsOneWidget);
      expect(find.text('التنزيل عبر بيانات الهاتف المحمول'), findsOneWidget);
      expect(
        find.text('سيتم تنزيل الوسائط باستخدام بيانات الجوال'),
        findsOneWidget,
      );
    });

    testWidgets('دايلوج التزامن: سلايدرين وملاحظة وموافق بيحفظ', (tester) async {
      DownloadSettings? saved;
      await tester.pumpWidget(_host(DownloadSettingsScreen(
        settings: const DownloadSettings(),
        onChanged: (value) => saved = value,
      )));
      await tester.tap(find.byKey(const ValueKey<String>('settings-concurrency')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('concurrency-wifi')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('concurrency-mobile')), findsOneWidget);
      expect(
        find.text('ملاحظة: قد يؤدي رفع هذا الرقم إلى إبطاء هاتفك.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey<String>('concurrency-ok')));
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
    });

    testWidgets('مفتاح الموبايل بيقلب القيمة وبيتحفظ', (tester) async {
      DownloadSettings? saved;
      await tester.pumpWidget(_host(DownloadSettingsScreen(
        settings: const DownloadSettings(),
        onChanged: (value) => saved = value,
      )));
      await tester.tap(find.byKey(const ValueKey<String>('mobile-switch')));
      await tester.pumpAndSettle();
      expect(saved?.mobileDataAllowed, isFalse);
    });

    testWidgets('حد السرعة: اختيار ٢ ميجا بيتحفظ', (tester) async {
      DownloadSettings? saved;
      await tester.pumpWidget(_host(DownloadSettingsScreen(
        settings: const DownloadSettings(),
        onChanged: (value) => saved = value,
      )));
      await tester.tap(find.byKey(const ValueKey<String>('settings-speed')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('speed-2048')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('speed-ok')));
      await tester.pumpAndSettle();
      expect(saved?.speedLimitKbps, 2048);
      expect(find.text('2 ميجا/ث'), findsOneWidget);
    });
  });
}
