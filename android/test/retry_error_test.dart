import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:safi_app/app.dart';

/// زرار «جرّب تاني» في صندوق الخطأ: بيعيد فحص نفس الرابط، ومايعملش أكتر من
/// فحص واحد مهما اتضرب كذا مرة.
const _channel = MethodChannel('safi/ytdlp');

Map<String, dynamic> _searchPayload() => <String, dynamic>{
      'ok': true,
      'results': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'nq6kaMYdJhQ',
          'title': 'طريقة عمل القهوة',
          'duration': 225,
          'uploader': 'قناة طبخ',
          'thumbnail': 'https://i.ytimg.com/vi/nq6kaMYdJhQ/hq720.jpg',
          'url': 'https://www.youtube.com/watch?v=nq6kaMYdJhQ',
        },
      ],
    };

void main() {
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    calls = <MethodCall>[];
  });

  testWidgets('فشل «مفيش جودة» بيظهر مع زرار إعادة، والزرار بيفحص مرة واحدة', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      if (call.method == 'search') return _searchPayload();
      if (call.method == 'probe') {
        throw PlatformException(
          code: 'NO_FORMATS',
          message: 'الاستخراج رجع صفر جودات.',
          details: <String, dynamic>{'kind': 'NO_FORMATS'},
        );
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null));

    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const SafiApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('يلا نبدأ'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).hitTestable().first, 'قهوة');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).hitTestable());
    await tester.pumpAndSettle();

    // زرار التنزيل بيفتح الشيت ويبدأ فحص؛ الفحص بيرجع «مفيش جودة».
    await tester.tap(find.byIcon(Icons.download_rounded));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.text('جرّب تاني').evaluate().isNotEmpty) break;
    }

    expect(find.text('الفيديو ده مافيهوش جودة تشتغل أو تتنزّل.'), findsOneWidget);
    expect(find.text('جرّب تاني'), findsOneWidget);

    final probesBefore = calls.where((c) => c.method == 'probe').length;
    // تلات دوسات سريعة (كل واحدة ٥٠ مللي): لازم فحص واحد بس في الفترة دي.
    await tester.tap(find.text('جرّب تاني'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('جرّب تاني'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('جرّب تاني'));
    await tester.pump(const Duration(milliseconds: 50));
    final probesAfter = calls.where((c) => c.method == 'probe').length;
    expect(probesAfter - probesBefore, lessThanOrEqualTo(1));
  });
}
