import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/innertube.dart';
import 'package:safi_app/services/probe_session.dart';
import 'package:safi_app/services/subtitles.dart';

/// الجودات بتيجي من المحرك بس، وInnerTube بيشتغل في نفس الوقت ومابيعطّلوش.
void main() {
  MediaInfo engineMedia({int formats = 3, List<SubtitleTrack> subs = const <SubtitleTrack>[]}) =>
      MediaInfo(
        title: 'من المحرك',
        uploader: 'قناة',
        source: 'youtube',
        durationSeconds: 120,
        formats: List<FormatOption>.generate(
          formats,
          (i) => FormatOption(
            id: 'f$i',
            label: '${720 + i}p',
            sub: 'MP4',
            kind: FormatKind.video,
            height: 720 + i,
            formatId: 'f$i',
            hasAudio: true,
            playUrl: 'https://x/$i',
          ),
        ),
        subtitles: subs,
      );

  InnerTubePlayer fastMedia({List<SubtitleTrack> subs = const <SubtitleTrack>[]}) =>
      InnerTubePlayer(
        title: 'من InnerTube',
        channel: 'قناة تانية',
        durationSeconds: 121,
        thumbnailUrl: 'https://i/1.jpg',
        subtitles: subs,
        client: 'ANDROID',
      );

  const arabic = SubtitleTrack(code: 'ar', name: 'عربي', url: 'https://t/ar');

  test('الجودات بتتنشر قبل ما InnerTube يرد', () async {
    final fastCompleter = Completer<InnerTubePlayer?>();
    final updates = <MediaInfo>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: 'x',
      engine: (_) async => engineMedia(),
      fast: (_) => fastCompleter.future,
      onUpdate: updates.add,
    );

    final media = await session.run();

    expect(media, isNotNull);
    expect(media!.formats.length, 3);
    expect(updates.single.formats.length, 3, reason: 'المحرك نشر جودات قبل InnerTube');
    expect(fastCompleter.isCompleted, isFalse, reason: 'InnerTube لسه ماوصلش');
  });

  test('InnerTube المتأخر بيضيف الترجمات ومابيلمسش الجودات', () async {
    final fastCompleter = Completer<InnerTubePlayer?>();
    final updates = <MediaInfo>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: 'x',
      engine: (_) async => engineMedia(),
      fast: (_) => fastCompleter.future,
      onUpdate: updates.add,
    );

    await session.run();
    fastCompleter.complete(fastMedia(subs: const <SubtitleTrack>[arabic]));
    await Future<void>.delayed(Duration.zero);

    expect(updates.length, 2);
    final late = updates.last;
    expect(late.formats.length, 3, reason: 'نفس الجودات بالظبط');
    expect(late.formats.map((f) => f.formatId), <String>['f0', 'f1', 'f2']);
    expect(late.subtitles.map((t) => t.code), contains('ar'));
    expect(late.title, 'من المحرك', reason: 'عنوان المحرك مايتغيّرش');
  });

  test('InnerTube الأول: بياناته بتتنشر من غير جودات، والمحرك بيضيف الجودات', () async {
    final engineCompleter = Completer<MediaInfo>();
    final updates = <MediaInfo>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: 'x',
      engine: (_) => engineCompleter.future,
      fast: (_) async => fastMedia(subs: const <SubtitleTrack>[arabic]),
      onUpdate: updates.add,
    );

    final pending = session.run();
    await Future<void>.delayed(Duration.zero);
    expect(updates.length, 1);
    expect(updates.single.formats, isEmpty);
    expect(updates.single.subtitles.length, 1);

    engineCompleter.complete(engineMedia());
    final media = await pending;
    expect(media!.formats.length, 3);
    expect(media.subtitles.map((t) => t.code), contains('ar'));
  });

  test('InnerTube فشل: نتيجة المحرك بتوصل عادي', () async {
    final updates = <MediaInfo>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: 'x',
      engine: (_) async => engineMedia(),
      fast: (_) async => throw StateError('inner tube down'),
      onUpdate: updates.add,
    );

    final media = await session.run();

    expect(media!.formats.length, 3);
    expect(updates.single.formats.length, 3);
  });

  test('نتيجة لفحص قديم مابتتنشرش', () async {
    var current = false;
    final updates = <MediaInfo>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: 'x',
      engine: (_) async => engineMedia(),
      fast: (_) async => fastMedia(),
      isCurrent: () => current,
      onUpdate: updates.add,
    );

    final media = await session.run();

    expect(media, isNotNull, reason: 'النتيجة بترجع للكولر');
    expect(updates, isEmpty, reason: 'بس ماتتنشرش على الشاشة');
  });

  test('بوابة الفحص: نداءين متزامنين = فحص واحد', () async {
    final gate = ProbeGate();
    var calls = 0;
    final completer = Completer<MediaInfo?>();
    Future<MediaInfo?> task() {
      calls++;
      return completer.future;
    }

    final a = gate.run('same-key', task);
    final b = gate.run('same-key', task);
    expect(gate.isRunning('same-key'), isTrue);
    expect(calls, 1);
    completer.complete(engineMedia());
    final results = await Future.wait(<Future<MediaInfo?>>[a, b]);
    expect(results.first, same(results.last));
    expect(calls, 1);
    expect(gate.isRunning('same-key'), isFalse, reason: 'بعد الخلاص المفتاح بيتشال');
  });

  // فيديو مالهوش ترجمة خالص: رد InnerTube وصل واتقري وفيه صفر تركات. ده
  // إجابة نهائية، فلازم يتقال «مفيش ترجمة» مش «ماعرفتش… جرّب تاني».
  test('InnerTube من غير تركات = اتفحصت ومفيش، مش فشل', () async {
    final media = await ProbeSession(
      url: 'https://youtu.be/x',
      videoId: 'x',
      engine: (_) async => engineMedia(),
      fast: (_) async => fastMedia(),
      onUpdate: (_) {},
    ).run();

    expect(media, isNotNull);
    expect(media!.subtitles, isEmpty);
    expect(media.captionsChecked, isTrue);
    expect(
      subtitleNoneText(
        source: 'youtube',
        captionsChecked: media.captionsChecked,
        timedOut: false,
        problem: false,
      ),
      'مفيش ترجمة في الفيديو ده.',
    );
  });
}
