import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/playback_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('safi/playback');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('التشغيل بيبعت العنوان والحالة', () async {
    final bridge = PlaybackServiceBridge(channel: channel);
    await bridge.start(title: 'فيديو', playing: true);
    expect(calls.single.method, 'start');
    expect((calls.single.arguments as Map)['title'], 'فيديو');
    expect((calls.single.arguments as Map)['playing'], true);
    bridge.dispose();
  });

  test('التحديث والإيقاف بيروحوا للخدمة', () async {
    final bridge = PlaybackServiceBridge(channel: channel);
    await bridge.update(title: 'فيديو', playing: false);
    await bridge.stop();
    expect(calls.map((call) => call.method).toList(), <String>['update', 'stop']);
    bridge.dispose();
  });

  test('أزرار الإشعار بترجع كأحداث', () async {
    final bridge = PlaybackServiceBridge(channel: channel);
    final seen = <String>[];
    final sub = bridge.actions.listen(seen.add);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'safi/playback',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('action', 'next'),
      ),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
    expect(seen, <String>['next']);
    await sub.cancel();
    bridge.dispose();
  });

  test('قناة مش موجودة: مفيش استثناء بيروح للمستخدم', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'unavailable');
    });
    final bridge = PlaybackServiceBridge(channel: channel);
    await bridge.start(title: 'x', playing: true);
    await bridge.stop();
    bridge.dispose();
  });
}
