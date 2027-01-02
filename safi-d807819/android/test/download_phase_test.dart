import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> saved(String phase) => <String, dynamic>{
        'id': 'job-1',
        'title': 'فيديو',
        'label': '1080p · MP4',
        'phase': phase,
        'percent': 42.0,
        'url': 'https://example.com/v',
      };

  test('الحالات الجديدة بتتحفظ وتتقري زي ما هي', () {
    for (final phase in [DownloadPhase.queued, DownloadPhase.paused]) {
      final item = DownloadItem.fromJson(saved(phase.name));
      expect(item.phase, phase);
      expect(DownloadItem.fromJson(item.toJson()).phase, phase);
    }
  });

  test('سجل قديم بحالات قديمة بيتقري عادي', () {
    expect(DownloadItem.fromJson(saved('running')).phase, DownloadPhase.running);
    expect(DownloadItem.fromJson(saved('done')).phase, DownloadPhase.done);
    expect(DownloadItem.fromJson(saved('failed')).phase, DownloadPhase.failed);
    expect(DownloadItem.fromJson(saved('cancelled')).phase, DownloadPhase.cancelled);
  });

  test('حالة مش معروفة بترجع لملغي بدل ما القراءة تفشل', () {
    expect(DownloadItem.fromJson(saved('something-new')).phase, DownloadPhase.cancelled);
    expect(DownloadItem.fromJson(saved('')).phase, DownloadPhase.cancelled);
  });

  test('الحالات المساعدة بتفرّق بين الشغال والمستني والمتوقف', () {
    final queued = DownloadItem.fromJson(saved('queued'));
    final running = DownloadItem.fromJson(saved('running'));
    final paused = DownloadItem.fromJson(saved('paused'));
    final done = DownloadItem.fromJson(saved('done'));

    expect(queued.isQueued, isTrue);
    expect(queued.isLive, isTrue);
    expect(queued.isActive, isFalse);
    expect(paused.isPaused, isTrue);
    expect(paused.isLive, isTrue);
    expect(running.isActive, isTrue);
    expect(done.isLive, isFalse);
  });

  test('السجل المحفوظ: الشغال بيتحول لفشل، والمستني والمتوقف بيفضلوا زي ما هم', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageService.historyKey: '['
          '{"id":"a","title":"شغال","phase":"running","percent":30},'
          '{"id":"b","title":"مستني","phase":"queued","percent":0},'
          '{"id":"c","title":"متوقف","phase":"paused","percent":55}'
          ']',
    });
    final items = await StorageService().loadHistory();
    expect(items.map((item) => item.phase).toList(), [
      DownloadPhase.failed,
      DownloadPhase.queued,
      DownloadPhase.paused,
    ]);
    expect(items[2].percent, 55);
  });

  test('التوقف المؤقت بيتحفظ بمكانه ونسبته عشان التكميل بعد إعادة التشغيل', () {
    final item = DownloadItem.fromJson(<String, dynamic>{
      'id': 'job-9',
      'title': 'محاضرة',
      'phase': 'paused',
      'percent': 63.0,
      'stagingKey': '1735000000000',
      'expectedBytes': 48000000,
      'url': 'https://example.com/v',
    });

    expect(item.phase, DownloadPhase.paused);
    expect(item.percent, 63);
    expect(item.stagingKey, '1735000000000');
    expect(item.expectedBytes, 48000000);

    final round = DownloadItem.fromJson(item.toJson());
    expect(round.stagingKey, '1735000000000');
    expect(round.percent, 63);
    expect(round.phase, DownloadPhase.paused);
  });

  test('سجل قديم من غير مفتاح التنزيل المؤقت بيتقري عادي', () {
    final item = DownloadItem.fromJson(<String, dynamic>{
      'id': 'old',
      'title': 'قديم',
      'phase': 'done',
    });
    expect(item.stagingKey, isNull);
    expect(item.expectedBytes, isNull);
  });

  test('إعدادات الطابور بتتحفظ وبتتقري، والقيمة الغريبة بترجع لواحد', () {
    expect(const AppSettings().concurrency, 1);
    // اتنين بالكتير: التنزيلات المتوازية محدودة عشان الذاكرة.
    expect(AppSettings.fromJson(const AppSettings(concurrency: 5).toJson()).concurrency, 2);
    expect(AppSettings.fromJson(<String, dynamic>{'concurrency': 9}).concurrency, 2);
    expect(AppSettings.fromJson(<String, dynamic>{'concurrency': 0}).concurrency, 1);
    expect(AppSettings.fromJson(<String, dynamic>{}).concurrency, 1);
  });
}
