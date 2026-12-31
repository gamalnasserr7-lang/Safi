import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/ytdlp_service.dart';

/// عقد قناة المجلد: الشاشة لازم تكلّم الجانب الأصلي فعلًا.
///
/// قرار «فين بيتكتب الملف» في الكوتلن (SafiFolder.publish قبل MediaStore)،
/// وده اللي بيتأكد منه على الجهاز؛ اللي هنا بيتأكد إن الاختيار والرجوع
/// للافتراضي بيوصلوا للكوتلن مش بيقفوا في الواجهة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('safi/folder');
  final calls = <String>[];
  String? nextPick;

  setUp(() {
    calls.clear();
    nextPick = 'Download/Safi';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'pick':
          return nextPick;
        case 'reset':
          return true;
        case 'current':
          return nextPick;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('اختيار مجلد بيروح للكوتلن وبيرجّع المسار', () async {
    final service = YtdlpService();
    final path = await service.pickDownloadFolder();
    expect(calls, contains('pick'));
    expect(path, 'Download/Safi');
  });

  test('إلغاء المنتقي (null) مابيغيّرش حاجة', () async {
    nextPick = null;
    final service = YtdlpService();
    expect(await service.pickDownloadFolder(), isNull);
    expect(calls, contains('pick'));
  });

  test('الرجوع للافتراضي بينادي reset', () async {
    final service = YtdlpService();
    expect(await service.resetDownloadFolder(), isTrue);
    expect(calls, contains('reset'));
  });

  test('قناة مش موجودة: مفيش استثناء، والمسار null', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    final service = YtdlpService();
    expect(await service.pickDownloadFolder(), isNull);
    expect(await service.resetDownloadFolder(), isFalse);
  });
}
