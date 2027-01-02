import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/error_mapper.dart';
import 'package:safi_app/widgets/browser_chrome.dart';
import 'package:safi_app/widgets/download_row.dart';

/// الحالات اللي بتعلّق المستخدم: صفحة مش بتحمّل، تنزيل واقف، ومحرك بيموت
/// في نص الشغل. كل واحدة لازم تسيب للمستخدم مخرج واضح.
void main() {
  group('صفحة مش بتحمّل', () {
    testWidgets('وهي بتحمّل: سطر تحميل، والرجوع والقفل شغالين', (tester) async {
      var closes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: BrowserChrome(
                surface: const ColoredBox(color: Color(0xFF101010)),
                loading: true,
                failed: false,
                firstLoad: false,
                canGoBack: false,
                onBack: () {},
                onReload: () {},
                onClose: () => closes++,
                onOpenExternal: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pump();
      expect(closes, 1);
    });

    testWidgets('لما تفشل: سطر واحد وزرار المتصفح، مفيش دايرة تحميل', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: BrowserChrome(
                surface: const ColoredBox(color: Color(0xFF101010)),
                loading: false,
                failed: true,
                firstLoad: false,
                canGoBack: false,
                onBack: () {},
                onReload: () {},
                onClose: () {},
                onOpenExternal: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('المتصفح'), findsWidgets);
    });
  });

  group('تنزيل واقف أو ميت', () {
    DownloadItem item(DownloadPhase phase, {String? message, double percent = 0}) => DownloadItem(
          id: 'd',
          title: 'فيديو طويل',
          label: '720p · MP4',
          phase: phase,
          percent: percent,
          message: message,
        );

    testWidgets('شغّال من غير سرعة: بيفضل بيقول بينزل ونسبته', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(children: <Widget>[
                DownloadRow(item: item(DownloadPhase.running, percent: 12), onCancel: () {}),
              ]),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('بينزل'), findsOneWidget);
      expect(find.text('12%'), findsOneWidget);
      expect(find.text('إيقاف مؤقت'), findsOneWidget);
    });

    testWidgets('المحرك مات في نص الاستخراج: مفيش نص تقني على الشاشة', (tester) async {
      const raw = 'ERROR: [youtube] abc: Unable to extract player response; '
          'Traceback (most recent call last): KeyError';
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(children: <Widget>[
                DownloadRow(item: item(DownloadPhase.failed, message: raw), onRetry: () {}),
              ]),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Traceback'), findsNothing);
      expect(find.textContaining('KeyError'), findsNothing);
      expect(find.textContaining('جرّب تاني'), findsNothing);
      // الصف بيفضل محايد والسبب الخام في صفحة الأدمن.
      expect(find.text('متوقف'), findsOneWidget);
    });

    testWidgets('مفيش نت: الرسالة الودّية بتظهر وسببها مش على الشاشة', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(children: <Widget>[
                DownloadRow(
                  item: item(DownloadPhase.failed,
                      message: 'ERROR: Unable to download webpage: <urlopen error [Errno -2] Name or service not known>'),
                  onRetry: () {},
                ),
              ]),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('مفيش نت'), findsWidgets);
      expect(find.textContaining('Errno'), findsNothing);
    });

    test('مفيش نص ودّي لخطأ غريب: بيرجع null بدل ما يخترع سبب', () {
      expect(ErrorMapper.friendlyTitle('KeyError: player response'), isNull);
      expect(ErrorMapper.friendlyTitle('ERROR: unable to download video data: HTTP Error 403'), isNull);
      expect(ErrorMapper.friendlyTitle(''), isNull);
    });
  });
}
