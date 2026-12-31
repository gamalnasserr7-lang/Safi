import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_counts.dart';

DownloadItem row(String id, DownloadPhase phase, {bool textOnly = false}) =>
    DownloadItem(
      id: id,
      title: 'عنوان $id',
      label: '360p · Safi',
      phase: phase,
      isTextOnly: textOnly,
    );

void main() {
  test('كل صف بيقع في شريحة واحدة بالظبط: المجموع = الكل', () {
    final items = <DownloadItem>[
      row('1', DownloadPhase.queued),
      row('2', DownloadPhase.running),
      row('3', DownloadPhase.paused),
      row('4', DownloadPhase.done),
      row('5', DownloadPhase.failed),
      row('6', DownloadPhase.cancelled),
      row('7', DownloadPhase.done, textOnly: true),
    ];
    final counts = downloadCounts(items);
    expect(counts.total, 7);
    final sum = counts.live + counts.done + counts.failed + counts.stopped;
    expect(sum, counts.total, reason: 'الشرائح لازم تساوي الكل');
    expect(counts.live, 2); // queued + running
    expect(counts.done, 2); // done + نص فقط done
    expect(counts.failed, 1);
    expect(counts.stopped, 2); // paused + cancelled
  });

  test('صف «نص فقط» بيتحسب في شريحته زي أي صف', () {
    final counts = downloadCounts(<DownloadItem>[
      row('a', DownloadPhase.done),
      row('b', DownloadPhase.done, textOnly: true),
      row('c', DownloadPhase.done, textOnly: true),
    ]);
    expect(counts.done, 3);
    expect(counts.chips.first, 3);
  });

  test('bucketOf كاملة: كل حالة ليها شريحة', () {
    for (final phase in DownloadPhase.values) {
      final bucket = bucketOf(row('x', phase));
      expect(DownloadBucket.values.contains(bucket), isTrue);
    }
    expect(bucketOf(row('x', DownloadPhase.paused)), DownloadBucket.stopped);
    expect(bucketOf(row('x', DownloadPhase.cancelled)), DownloadBucket.stopped);
    expect(bucketOf(row('x', DownloadPhase.queued)), DownloadBucket.live);
    expect(bucketOf(row('x', DownloadPhase.running)), DownloadBucket.live);
    expect(bucketOf(row('x', DownloadPhase.done)), DownloadBucket.done);
    expect(bucketOf(row('x', DownloadPhase.failed)), DownloadBucket.failed);
  });

  test('قايمة فاضية: كل الشرائح صفر', () {
    final counts = downloadCounts(const <DownloadItem>[]);
    expect(counts.chips, <int>[0, 0, 0, 0, 0]);
  });
}
