import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:safi_app/app.dart';

/// البحث وتحويل الرابط: لازم يبان إن فيه شغل بيحصل. قبل كده الشاشة كانت
/// بتقعد سايبة، والمستخدم مايفرقش بين بحث بطيء وزرار ميت.
const _channel = MethodChannel('safi/ytdlp');

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SafiApp());
  await tester.pumpAndSettle();
  await tester.tap(find.text('يلا نبدأ'));
  await tester.pump();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  void mock(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async => handler(call));
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null));
  }

  testWidgets('بحث شغّال: بلوك انتظار بيقفل لوحده لما النتايج توصل', (tester) async {
    final pending = Completer<Object?>();
    mock((call) async {
      if (call.method == 'search') return pending.future;
      return null;
    });

    await _open(tester);
    await tester.enterText(find.byType(TextField).hitTestable().first, 'قهوة');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('استنى شوية… بندوّر على الفيديوهات'), findsOneWidget);

    pending.complete(<String, dynamic>{'ok': true, 'results': <Map<String, dynamic>>[]});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('استنى شوية… بندوّر على الفيديوهات'), findsNothing);
  });

  testWidgets('رابط ملزوق: بلوك انتظار لحد ما الكارت يظهر', (tester) async {
    final pending = Completer<Object?>();
    mock((call) async {
      if (call.method == 'probe') return pending.future;
      return null;
    });

    await _open(tester);
    await tester.enterText(
      find.byType(TextField).hitTestable().first,
      'https://www.youtube.com/watch?v=nq6kaMYdJhQ',
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded).hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('استنى شوية… بنجيب الفيديو'), findsOneWidget);

    pending.completeError(PlatformException(code: 'ENGINE', message: 'مفيش نت.'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('استنى شوية… بنجيب الفيديو'), findsNothing);
  });
}
