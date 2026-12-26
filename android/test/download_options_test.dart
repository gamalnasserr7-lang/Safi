import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_options.dart';

void main() {
  group('فلاجز الترجمة', () {
    test('بدون ترجمة مفيش أي فلاج', () {
      expect(subtitleOptions(SubtitleChoice.none), isEmpty);
      expect(subtitleOptions(SubtitleChoice.none, embed: true), isEmpty);
    });

    test('عربي بيطلب اللغات العربية والمنشورة والتلقائية', () {
      final flags = subtitleOptions(SubtitleChoice.arabic);
      expect(flags.map((option) => option.key).toList(), [
        '--write-subs',
        '--write-auto-subs',
        '--sub-langs',
      ]);
      expect(flags.last.value, 'ar.*');
    });

    test('إنجليزي بيطلب en فقط', () {
      expect(subtitleOptions(SubtitleChoice.english).last.value, 'en.*');
    });

    test('تلقائي بيطلب العربي والإنجليزي', () {
      expect(subtitleOptions(SubtitleChoice.auto).last.value, 'ar.*,en.*');
    });

    test('التثبيت جوّه الفيديو بيضيف --embed-subs في الآخر', () {
      final flags = subtitleOptions(SubtitleChoice.arabic, embed: true);
      expect(flags.map((option) => option.key).toList().last, '--embed-subs');
      expect(flags.where((option) => option.key == '--embed-subs').length, 1);
    });
  });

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
        extras: subtitleOptions(SubtitleChoice.auto, embed: true),
      );
      final back = DownloadItem.fromJson(item.toJson());
      expect(back.extras.length, 4);
      expect(back.extras.last.key, '--embed-subs');
      expect(back.extras[2].value, 'ar.*,en.*');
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

    test('صيغ غلط بترجع null', () {
      for (final bad in ['', ' ', 'abc', '1', '1:', ':30', '1:60', '60:00', '1:2:3:4', '-1:00', '1:5a', '99:99:99']) {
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

    test('المقطع السليم بيطلع فلاجين', () {
      final flags = trimOptions(600, 630);
      expect(flags.length, 2);
      expect(flags.first.key, '--download-sections');
      expect(flags.first.value, '*00:10:00-00:10:30');
      expect(flags.last.key, '--force-keyframes-at-cuts');
      expect(flags.last.value, isNull);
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
      expect(trimProblem('1', '2', durationSeconds: 600), isNotNull);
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
