import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

DownloadItem item(String id, {DownloadPhase phase = DownloadPhase.done}) => DownloadItem(
      id: id,
      title: 'عنوان $id',
      label: '1080p · MP4',
      phase: phase,
      percent: phase == DownloadPhase.done ? 100 : 40,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final storage = StorageService();

  group('سجل التنزيلات', () {
    test('بيرجع فاضي أول مرة', () async {
      expect(await storage.loadHistory(), isEmpty);
      expect(await storage.hasSettings(), isFalse);
    });

    test('الحفظ والقراءة بيرجّعوا نفس الحقول', () async {
      await storage.saveHistory([
        item('a'),
        DownloadItem(
          id: 'b',
          title: 'فاشل',
          label: '720p',
          phase: DownloadPhase.failed,
          percent: 100,
          message: 'ERROR: Postprocessing: ffmpeg not found',
        ),
      ]);
      final loaded = await storage.loadHistory();
      expect(loaded, hasLength(2));
      expect(loaded.first.id, 'a');
      expect(loaded.first.phase, DownloadPhase.done);
      expect(loaded.first.percent, 100);
      expect(loaded.last.message, contains('ffmpeg not found'));
    });

    test('مابيزيدش عن ٢٠٠ عنصر', () async {
      final many = List.generate(250, (index) => item('id-$index'));
      await storage.saveHistory(many);
      final loaded = await storage.loadHistory();
      expect(loaded, hasLength(StorageService.maxHistory));
      expect(loaded.first.id, 'id-0', reason: 'الأحدث بيفضل الأول');
      expect(loaded.last.id, 'id-199');
    });

    test('عنصر بحقول ناقصة بيتقرأ بقيم افتراضية', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageService.historyKey: jsonEncode([
          <String, dynamic>{'id': 'only-id'},
          <String, dynamic>{'title': 'من غير id', 'percent': 'مش رقم'},
          <String, dynamic>{'id': 42, 'phase': 'something-old'},
          'مش خريطة',
        ]),
      });
      final loaded = await storage.loadHistory();
      expect(loaded, hasLength(3), reason: 'العنصر اللي مش خريطة بيتشال وبس');
      expect(loaded[0].title, 'بدون عنوان');
      expect(loaded[0].phase, DownloadPhase.cancelled);
      expect(loaded[1].id, isNotEmpty);
      expect(loaded[1].percent, 0);
      expect(loaded[2].id, isNotEmpty);
    });

    test('تنزيل كان شغّال بيتحوّل لفشل مش «تنزيل»', () async {
      await storage.saveHistory([item('live', phase: DownloadPhase.running)]);
      final loaded = await storage.loadHistory();
      expect(loaded.single.phase, DownloadPhase.failed);
      expect(loaded.single.message, contains('اتقطع'));
    });

    test('بيانات إعادة المحاولة والملف بتفضل بعد إعادة التشغيل', () async {
      await storage.saveHistory([
        DownloadItem(
          id: 'failed-1',
          title: 'فاشل',
          label: '1080p · MP4',
          phase: DownloadPhase.failed,
          percent: 100,
          message: 'ERROR: HTTP Error 403',
          url: 'https://www.youtube.com/watch?v=abc123',
          formatId: '137',
          height: 1080,
          kind: FormatKind.video,
        ),
        DownloadItem(
          id: 'done-1',
          title: 'خلص',
          label: 'MP3 320 · صوت',
          phase: DownloadPhase.done,
          percent: 100,
          url: 'https://youtu.be/xyz',
          audioFormat: 'mp3',
          audioQuality: '320',
          kind: FormatKind.audio,
          isAudio: true,
          savedPath: 'Music/Safi/xyz.mp3',
        ),
      ]);
      final loaded = await storage.loadHistory();
      expect(loaded[0].url, 'https://www.youtube.com/watch?v=abc123');
      expect(loaded[0].formatId, '137');
      expect(loaded[0].height, 1080);
      expect(loaded[0].kind, FormatKind.video);
      expect(loaded[1].savedPath, 'Music/Safi/xyz.mp3');
      expect(loaded[1].isAudio, isTrue);
      expect(loaded[1].audioFormat, 'mp3');
      expect(loaded[1].audioQuality, '320');
    });

    test('ملف تالف بيرجع قائمة فاضية بدل ما يقع', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageService.historyKey: '{مش JSON',
      });
      expect(await storage.loadHistory(), isEmpty);
    });

    test('حذف عنصر بيشيله من السجل بس', () async {
      await storage.saveHistory([item('keep'), item('drop'), item('keep2')]);
      final loaded = await storage.loadHistory()..removeWhere((entry) => entry.id == 'drop');
      await storage.saveHistory(loaded);
      final after = await storage.loadHistory();
      expect(after.map((entry) => entry.id), ['keep', 'keep2']);
    });

    test('مسح السجل بيفضي التخزين', () async {
      await storage.saveHistory([item('a')]);
      await storage.clearHistory();
      expect(await storage.loadHistory(), isEmpty);
    });
  });

  group('الإعدادات', () {
    test('القيم الافتراضية لما مفيش حاجة محفوظة', () async {
      final settings = await storage.loadSettings();
      expect(settings.folder, 'Download/Safi');
      expect(settings.defaultQuality, '1080p');
      // «واي فاي فقط» مقفولة افتراضيًا: التنزيل على أي شبكة لحد ما المستخدم
      // يفعّلها بنفسه.
      expect(settings.wifiOnly, isFalse);
      // «كشف الروابط في الحافظة» مفتوح افتراضيًا.
      expect(settings.clipboardDetection, isTrue);
      expect(settings.revision, AppSettings.currentRevision);
    });

    test('إعدادات قديمة من غير revision بتاخد الافتراضي الجديد مرة واحدة', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageService.settingsKey: jsonEncode(<String, dynamic>{
          'folder': 'Movies/Safi',
          'clipboardDetection': false,
        }),
      });
      final settings = await storage.loadSettings();
      expect(settings.folder, 'Movies/Safi');
      expect(settings.clipboardDetection, isTrue);
      expect(settings.revision, AppSettings.currentRevision);
    });

    test('إعدادات عليها رقم الإصدار الحالي بتحترم اختيار المستخدم', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageService.settingsKey: jsonEncode(<String, dynamic>{
          'clipboardDetection': false,
          'revision': AppSettings.currentRevision,
        }),
      });
      final settings = await storage.loadSettings();
      expect(settings.clipboardDetection, isFalse);
    });

    test('الحفظ والقراءة', () async {
      await storage.saveSettings(const AppSettings(
        folder: 'Movies/Safi',
        defaultQuality: '720p',
        wifiOnly: false,
        clipboardDetection: true,
      ));
      final settings = await storage.loadSettings();
      expect(settings.folder, 'Movies/Safi');
      expect(settings.defaultQuality, '720p');
      expect(settings.wifiOnly, isFalse);
      expect(settings.clipboardDetection, isTrue);
      expect(await storage.hasSettings(), isTrue);
    });

    test('إعدادات ناقصة أو بنوع غلط بترجع للافتراضي', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageService.settingsKey: jsonEncode(<String, dynamic>{
          'folder': '',
          'wifiOnly': 'yes',
          'clipboardDetection': true,
        }),
      });
      final settings = await storage.loadSettings();
      expect(settings.folder, 'Download/Safi');
      expect(settings.wifiOnly, isFalse);
      expect(settings.clipboardDetection, isTrue);
      expect(settings.defaultQuality, '1080p');
    });
  });

  group('آخر تحديث للمحرك', () {
    test('مفيش تحديث قبل كده', () async {
      expect(await storage.loadEngineUpdateDate(), isNull);
      expect(await storage.loadEngineVersion(), isNull);
    });

    test('بيسجّل التاريخ والإصدار', () async {
      final at = DateTime.parse('2026-12-26T12:00:00Z');
      await storage.saveEngineUpdate(at: at, version: '2026.12.12');
      expect((await storage.loadEngineUpdateDate())!.toUtc(), at.toUtc());
      expect(await storage.loadEngineVersion(), '2026.12.12');
    });
  });
}
