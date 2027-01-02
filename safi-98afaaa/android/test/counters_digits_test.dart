import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/format_utils.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_counts.dart';
import 'package:safi_app/widgets/search_results.dart';

DownloadItem _item(String id, DownloadPhase phase) => DownloadItem(
      id: id,
      title: 'فيديو $id',
      label: '1080p · MP4',
      phase: phase,
    );

void main() {
  group('العدّادات', () {
    test('خمس شرائح ومجموعها يساوي الكل', () {
      final counts = downloadCounts(<DownloadItem>[
        _item('a', DownloadPhase.running),
        _item('b', DownloadPhase.queued),
        _item('c', DownloadPhase.done),
        _item('d', DownloadPhase.failed),
        _item('e', DownloadPhase.paused),
        _item('f', DownloadPhase.cancelled),
      ]);
      expect(counts.total, 6);
      expect(counts.live, 2, reason: 'شغّال + في الانتظار');
      expect(counts.done, 1);
      expect(counts.failed, 1);
      expect(counts.stopped, 2, reason: 'متوقف + ملغي');
      expect(
        counts.live + counts.done + counts.failed + counts.stopped,
        counts.total,
      );
      expect(counts.chips, <int>[6, 2, 1, 1, 2]);
    });

    test('اللي في الانتظار مش «متوقف»', () {
      expect(countsAsStopped(_item('q', DownloadPhase.queued)), isFalse);
      expect(countsAsLive(_item('q', DownloadPhase.queued)), isTrue);
      expect(countsAsStopped(_item('p', DownloadPhase.paused)), isTrue);
      expect(countsAsStopped(_item('c', DownloadPhase.cancelled)), isTrue);
    });

    test('قايمة فاضية: كله صفر', () {
      final counts = downloadCounts(const <DownloadItem>[]);
      expect(counts.chips, <int>[0, 0, 0, 0, 0]);
    });
  });

  group('الأرقام العربية', () {
    test('كل رقم لاتيني بيتحول لعربي', () {
      expect(arabicDigits('0123456789'), '٠١٢٣٤٥٦٧٨٩');
      expect(arabicDigits('3 محددين'), '٣ محددين');
      expect(arabicDigits('لا أرقام'), 'لا أرقام');
      expect(arabicDigits(''), '');
    });

    test('عدّاد المشاهدات عربي من غير حروف لاتينية', () {
      expect(formatViews(481), '٤٨١ مشاهدة');
      expect(formatViews(12000), '١٢ ألف مشاهدة');
      // الفاصلة العشرية عربية (٫) مش لاتينية: النقطة جوه نص عربي بتلخبط.
      expect(formatViews(1200000), '١\u066B٢ مليون مشاهدة');
      for (final value in <int>[7, 481, 12000, 1200000]) {
        final text = formatViews(value)!;
        expect(RegExp(r'[0-9]').hasMatch(text), isFalse, reason: text);
      }
    });

    test('مفيش مشاهدات معروفة: مفيش سطر', () {
      expect(formatViews(null), isNull);
      expect(formatViews(0), isNull);
    });
  });
}
