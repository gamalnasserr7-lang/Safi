import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_options.dart';

void main() {

  group('حفظ الخيارات مع العنصر', () {
    test('الخيار بيتحفظ ويتقري زي ما هو', () {
      const option = DownloadOption('--sub-langs', 'ar.*');
      final back = DownloadOption.fromJson(option.toJson());
      expect(back, option);
      expect(DownloadOption('--write-subs').toJson()['value'], isNull);
    });

    test('خيار مش مفهوم بيتم تجاهله', () {
      expect(DownloadOption.fromJson(null), isNull);
      expect(DownloadOption.fromJson('--embed-subs'), isNull);
      expect(DownloadOption.fromJson(<String, dynamic>{'value': 'x'}), isNull);
      expect(DownloadOption.fromJson(<String, dynamic>{'key': '  '}), isNull);
    });

    test('خيارات العنصر بتفضل بعد الحفظ والقراءة', () {
      final item = DownloadItem(
        id: 'a',
        title: 'فيديو',
        label: '1080p · MP4',
        phase: DownloadPhase.queued,
        extras: const <DownloadOption>[
          DownloadOption('--download-sections', '*1:00-2:00'),
          DownloadOption('--force-keyframes-at-cuts'),
        ],
      );
      final back = DownloadItem.fromJson(item.toJson());
      expect(back.extras.length, 2);
      expect(back.extras.first.key, '--download-sections');
      expect(back.extras.first.value, '*1:00-2:00');
    });

    test('سجل قديم من غير خيارات بيتقري عادي', () {
      final back = DownloadItem.fromJson(<String, dynamic>{
        'id': 'old',
        'title': 'قديم',
        'phase': 'done',
      });
      expect(back.extras, isEmpty);
    });
  });

  group('قراءة mm:ss', () {
    test('صيغ صحيحة', () {
      expect(parseMmSs('00:30'), 30);
      expect(parseMmSs('1:05'), 65);
      expect(parseMmSs('10:00'), 600);
      expect(parseMmSs('59:59'), 3599);
      expect(parseMmSs('1:00:00'), 3600);
      expect(parseMmSs(' 02:15 '), 135);
    });

    test('الكتابة المرنة: ثواني لوحدها أو نقطة أو فاصلة', () {
      expect(parseMmSs('80'), 80);
      expect(parseMmSs('1.20'), 80);
      expect(parseMmSs('1,20'), 80);
      expect(parseMmSs('1\u066B20'), 80);
      expect(parseMmSs('0.05'), 5);
      expect(parseMmSs('2:05'), 125);
    });

    test('الشكل اللي بيتعرض للمستخدم', () {
      expect(formatTrimInput(80), '1:20');
      expect(formatTrimInput(5), '0:05');
      expect(formatTrimInput(3725), '1:02:05');
    });

    test('صيغ غلط بترجع null', () {
      for (final bad in ['', ' ', 'abc', '1:', ':30', '1:60', '60:00', '1:2:3:4', '-1:00', '1:5a', '99:99:99', '1.60', '1..2']) {
        expect(parseMmSs(bad), isNull, reason: bad);
      }
    });
  });

  group('فلاجز المقطع', () {
    test('المقطع بيتحول لصيغة HH:MM:SS', () {
      expect(formatSectionTime(0), '00:00:00');
      expect(formatSectionTime(90), '00:01:30');
      expect(formatSectionTime(3661), '01:01:01');
    });

    test('المقطع بيطلع علامة داخلية واحدة، مش فلاج للمحرك', () {
      final flags = trimOptions(600, 630);
      expect(flags.length, 1);
      expect(flags.single.key, trimMarkerKey);
      expect(flags.single.value, '*00:10:00-00:10:30');
      // مفيش أي فلاج قص بيوصل للمحرك: القص محلي.
      expect(
        flags.any((option) => option.key == '--download-sections'),
        isFalse,
      );
    });

    test('مقطع مقلوب أو فاضي مابيطلعش فلاجز', () {
      expect(trimOptions(100, 100), isEmpty);
      expect(trimOptions(100, 60), isEmpty);
    });
  });

  group('التحقق من المقطع', () {
    test('الحقلين فاضيين معناه الفيديو كله', () {
      expect(trimProblem('', '', durationSeconds: 600), isNull);
      expect(trimOptions(0, 0), isEmpty);
    });

    test('حقل واحد فاضي خطأ', () {
      expect(trimProblem('01:00', '', durationSeconds: 600), isNotNull);
      expect(trimProblem('', '02:00', durationSeconds: 600), isNotNull);
    });

    test('صيغة غلط خطأ', () {
      expect(trimProblem('1:99', '2:00', durationSeconds: 600), isNotNull);
      expect(trimProblem('aa:bb', '00:30', durationSeconds: 600), isNotNull);
    });

    test('النهاية قبل البداية خطأ', () {
      expect(trimProblem('05:00', '01:00', durationSeconds: 600), isNotNull);
    });

    test('بره مدة الفيديو خطأ', () {
      expect(trimProblem('11:00', '12:00', durationSeconds: 600), isNotNull);
      expect(trimProblem('01:00', '11:00', durationSeconds: 600), isNotNull);
    });

    test('مقطع سليم', () {
      expect(trimProblem('01:00', '02:30', durationSeconds: 600), isNull);
      expect(trimProblem('00:00', '00:45', durationSeconds: null), isNull);
    });
  });

}
