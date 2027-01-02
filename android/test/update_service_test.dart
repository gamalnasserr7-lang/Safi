import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/update_service.dart';

String release({String? body, List<Map<String, Object>>? assets}) => jsonEncode(<String, Object?>{
      'tag_name': 'latest',
      'body': body ?? '## صافي - أحدث نسخة\n\n| الجهاز | الملف |\n\nversionCode: 42\n',
      'assets': assets ??
          <Map<String, Object>>[
            {
              'name': 'app-release.apk',
              'size': 66505250,
              'browser_download_url': 'https://github.com/x/Safi/releases/download/latest/app-release.apk',
            },
            {'name': 'Safi-Setup.exe', 'size': 279383875, 'browser_download_url': 'https://github.com/x/Safi-Setup.exe'},
          ],
    });

void main() {
  group('قراءة صفحة الإصدارات', () {
    test('إصدار أحدث بيتقرأ بالحجم والرابط', () {
      final info = UpdateService.parseRelease(release(), currentVersionCode: 41);
      expect(info, isNotNull);
      expect(info!.versionCode, 42);
      expect(info.sizeBytes, 66505250);
      expect(info.downloadUrl, endsWith('app-release.apk'));
    });

    test('نفس الرقم معناه مفيش تحديث', () {
      final info = UpdateService.parseRelease(release(), currentVersionCode: 42);
      expect(info!.versionCode, 42);
      expect(info.versionCode > 42, isFalse);
    });

    test('من غير رقم إصدار بيرجع null مش «محدّث»', () {
      final info = UpdateService.parseRelease(
        release(body: '## صافي - أحدث نسخة\n\n| أندرويد | app-release.apk |\n'),
        currentVersionCode: 1,
      );
      expect(info, isNull);
    });

    test('من غير ملف APK بيرجع null', () {
      final info = UpdateService.parseRelease(
        release(assets: <Map<String, Object>>[
          {'name': 'Safi-Setup.exe', 'size': 1, 'browser_download_url': 'https://x'},
        ]),
        currentVersionCode: 1,
      );
      expect(info, isNull);
    });

    test('رد مش JSON بيرجع null', () {
      expect(UpdateService.parseRelease('not json', currentVersionCode: 1), isNull);
      expect(UpdateService.parseRelease('[]', currentVersionCode: 1), isNull);
    });
  });

  test('الحالات كلها موجودة عشان الواجهة تفرّق بينهم', () {
    expect(UpdateCheckStatus.values,
        containsAll([UpdateCheckStatus.upToDate, UpdateCheckStatus.available, UpdateCheckStatus.failed]));
  });

  group('رقم الإصدار', () {
    test('إزاحة المعمارية بتتشال قبل المقارنة', () {
      // 62 + 2000 (arm64) = 2062، والريبو بينشر 62.
      expect(UpdateService.buildNumberOf(2062), 62);
      expect(UpdateService.buildNumberOf(62), 62);
      expect(UpdateService.buildNumberOf(0), 0);
      expect(UpdateService.buildNumberOf(1000), 1000);
    });

    test('نشر أحدث من اللي على الجهاز بيتقال عنه تحديث', () {
      const raw = '{"body":"versionCode: 63","assets":[{"name":"app-release.apk","size":10,"browser_download_url":"https://x/a.apk"}]}';
      final info = UpdateService.parseRelease(raw, currentVersionCode: 2062);
      expect(info?.versionCode, 63);
      // اللي على الجهاز 2062 يعني بناء 62، والمنشور 63 => فيه تحديث.
      expect(UpdateService.buildNumberOf(2062) < info!.versionCode, isTrue);
    });
  });
}
