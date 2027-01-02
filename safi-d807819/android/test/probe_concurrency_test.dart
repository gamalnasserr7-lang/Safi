import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/probe_session.dart';

MediaInfo _media({String title = 'فيديو', List<FormatOption> formats = const <FormatOption>[]}) =>
    MediaInfo(
      title: title,
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 60,
      formats: formats,
    );

void main() {
  group('طلبات مكررة لنفس الفيديو', () {
    test('نفس المفتاح بيتنفذ مرة واحدة والتاني بيستنى نفس النتيجة', () async {
      final gate = ProbeGate();
      var runs = 0;
      final first = gate.run('video-1|false|false|', () async {
        runs++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return _media();
      });
      final second = gate.run('video-1|false|false|', () async {
        runs++;
        return _media(title: 'نسخة تانية');
      });
      final results = await Future.wait(<Future<MediaInfo?>>[first, second]);
      expect(runs, 1);
      expect(identical(results[0], results[1]), isTrue);
    });

    test('مفتاح مختلف بيعمل شغل لوحده', () async {
      final gate = ProbeGate();
      var runs = 0;
      Future<MediaInfo?> task() async {
        runs++;
        return _media();
      }

      await gate.run('a', task);
      await gate.run('b', task);
      expect(runs, 2);
    });
  });

  group('فحص جديد أثناء فحص قديم', () {
    test('رد متأخر لفحص قديم مايلمسش الشاشة', () async {
      final updates = <String>[];
      var current = true;
      final engine = Completer<MediaInfo>();
      final session = ProbeSession(
        url: 'https://www.youtube.com/watch?v=old',
        videoId: null,
        engine: (_) => engine.future,
        fast: (_) async => null,
        onUpdate: (media) => updates.add(media.title),
        isCurrent: () => current,
      );
      final running = session.run();
      current = false; // المستخدم فتح فيديو تاني
      engine.complete(_media(title: 'القديم'));
      final result = await running;
      expect(result, isNotNull);
      expect(updates, isEmpty);
    });

    test('رد في وقته بيوصل للشاشة', () async {
      final updates = <String>[];
      final session = ProbeSession(
        url: 'https://www.youtube.com/watch?v=new',
        videoId: null,
        engine: (_) async => _media(title: 'الجديد'),
        fast: (_) async => null,
        onUpdate: (media) => updates.add(media.title),
        isCurrent: () => true,
      );
      await session.run();
      expect(updates, <String>['الجديد']);
    });
  });

  group('نتيجة ناقصة', () {
    test('نتيجة فيها جودات قليلة بتتحفظ وترجماتها ماتضيعش', () {
      final media = _media(
        formats: const <FormatOption>[
          FormatOption(id: '18', label: '360p', sub: 'MP4', kind: FormatKind.video, formatId: '18'),
        ],
      );
      final merged = mergeFormatsEvent(media, <String, dynamic>{
        'formats': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': '18',
            'label': '360p',
            'sub': 'MP4',
            'kind': 'video',
            'formatId': '18',
          },
        ],
        'subtitles': <Map<String, dynamic>>[
          <String, dynamic>{'code': 'ar', 'name': 'العربية', 'auto': false},
        ],
      });
      expect(merged.formats, isNotEmpty);
      expect(merged.subtitles.length, 1);
    });
  });
}
