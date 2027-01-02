import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/pip_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('الشاشة تتفضّل صاحية: الأمر بيوصل للقناة بالحالة الصح', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('safi/pip'), (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('safi/pip'), null);
    });

    final service = PipService();
    await service.keepScreenOn(true);
    await service.keepScreenOn(false);

    expect(calls.map((call) => call.method).toList(), <String>[
      'keepScreenOn',
      'keepScreenOn',
    ]);
    expect((calls.first.arguments as Map<Object?, Object?>)['on'], isTrue);
    expect((calls.last.arguments as Map<Object?, Object?>)['on'], isFalse);
  });
}
