import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safi_app/app.dart';

/// اللصق/المشاركة بتبدأ من الأول: أي شاشة مفتوحة فوق التطبيق بتتقفل،
/// والرابط الجديد بياخد المكان وبيبدأ الفحص اللي بيفتح شيت الجودة.
void main() {
  testWidgets('مشاركة رابط وشاشة مفتوحة: الشاشة بتتقفل والرابط بيتحط',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final probed = <String>[];
    for (final name in <String>['safi/ytdlp', 'safi/ytdlp/progress', 'safi/share', 'safi/admin']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        if (name == 'safi/ytdlp' && call.method == 'probe') {
          final args = call.arguments as Map?;
          probed.add('${args?['url']}');
        }
        return null;
      });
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

    // شاشة مفتوحة فوق الرئيسية، زي أي شاشة المستخدم بيقفلها بنفسه.
    final nav = SafiApp.navigatorKey.currentState;
    expect(nav, isNotNull);
    nav!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('شاشة قديمة')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('شاشة قديمة'), findsOneWidget);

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

    // الشاشة القديمة اتقفلت خلاص، والرابط بقى هو اللي في شريط البحث،
    // والفحص بدأ على الرابط المشترك.
    expect(find.text('شاشة قديمة'), findsNothing);
    final field = tester.widgetList<EditableText>(find.byType(EditableText))
        .map((e) => e.controller.text)
        .join(' | ');
    expect(field, contains('https://youtu.be/nq6kaMYdJhQ'));
    expect(probed.join(' | '), contains('nq6kaMYdJhQ'));
  });
}
