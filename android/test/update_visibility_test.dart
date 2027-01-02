import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/update_service.dart';
import 'package:safi_app/widgets/update_prompt.dart';

/// التحديث لازم يتشاف: كارت في نص الشاشة أول ما يفتح، وشريط بيفضل بعد ما
/// يقفله، ونقطة على الإعدادات. ومفيش إزعاج لما التطبيق محدّث.
void main() {
  group('قرار ظهور الكارت', () {
    test('بيظهر لما فيه نسخة أحدث ولسه مظهرش في الفتحة دي', () {
      expect(shouldShowUpdatePrompt(status: UpdateCheckStatus.available, alreadyShown: false), isTrue);
    });

    test('مايتكررش في نفس الفتحة', () {
      expect(shouldShowUpdatePrompt(status: UpdateCheckStatus.available, alreadyShown: true), isFalse);
    });

    test('مابيظهرش خالص لما التطبيق محدّث أو لسه بيفحص أو فشل', () {
      for (final status in <UpdateCheckStatus>[
        UpdateCheckStatus.upToDate,
        UpdateCheckStatus.checking,
        UpdateCheckStatus.idle,
        UpdateCheckStatus.failed,
      ]) {
        expect(shouldShowUpdatePrompt(status: status, alreadyShown: false), isFalse, reason: status.name);
      }
    });
  });

  testWidgets('الشريط بيفضل تحت العنوان وليه زرار حدّث', (tester) async {
    var updates = 0;
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: UpdateBar(onUpdate: () => updates++, version: '68'),
        ),
      ),
    ));
    await tester.pump();

    expect(find.textContaining('في تحديث جديد لصافي'), findsOneWidget);
    expect(find.textContaining('68'), findsOneWidget);
    await tester.tap(find.text('حدّث'));
    await tester.pump();
    expect(updates, 1);
  });

  testWidgets('الكارت: تحديث بيفتح التنزيل، والإكس بيقفله', (tester) async {
    var updates = 0;
    var dismissed = 0;
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: UpdatePromptCard(
            version: '68',
            onUpdate: () => updates++,
            onDismiss: () => dismissed++,
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(find.textContaining('في تحديث جديد لصافي'), findsOneWidget);
    await tester.tap(find.text('تحديث'));
    await tester.pump();
    expect(updates, 1);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(dismissed, 1);

    await tester.tap(find.text('بعدين'));
    await tester.pump();
    expect(dismissed, 2);
    expect(updates, 1);
  });
}
