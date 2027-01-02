import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/probe_session.dart';
import 'package:safi_app/services/subtitles.dart';

/// القراءة بالجافا مابتلمسش قايمة الترجمات.
///
/// الحالة اللي كسرت الشاشة: الجافا رجّعت `captionsChecked=true` وترجمات
/// فاضية، فالواجهة صدّقت إن «اتأكدنا إن مفيش ترجمة» ومسحت التركة اللي
/// InnerTube جابها.
void main() {
  MediaInfo media({
    required List<FormatOption> formats,
    List<SubtitleTrack> subtitles = const <SubtitleTrack>[],
    bool captionsChecked = false,
  }) => MediaInfo(
    title: 'فيديو',
    uploader: 'قناة',
    source: 'youtube',
    durationSeconds: 60,
    formats: formats,
    subtitles: subtitles,
    captionsChecked: captionsChecked,
  );

  test('ترجمات InnerTube تفضل موجودة بعد ما الجافا ترد بصفوف أكتر', () async {
    final updates = <MediaInfo>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: null,
      engine: (_) async => media(formats: const <FormatOption>[]),
      fast: (_) async => null,
      native: (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return media(
          formats: List<FormatOption>.generate(
            10,
            (i) => FormatOption(
              id: 'n$i',
              label: '${360 * (i + 1)}p',
              sub: 'mp4',
              kind: FormatKind.video,
              playUrl: 'https://v/$i',
            ),
          ),
        );
      },
      onUpdate: updates.add,
    );

    // InnerTube سبق بصفوف وترجمة واحدة.
    final fast = media(
      formats: <FormatOption>[
        const FormatOption(
          id: 'f1',
          label: '720p',
          sub: 'mp4',
          kind: FormatKind.video,
          playUrl: 'https://v/f1',
        ),
      ],
      subtitles: const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://x/ar'),
      ],
    );
    // نبدأ الجلسة، وبعدها نطبّق صفوف InnerTube زي ما بيحصل في التطبيق.
    final run = session.run();
    session.applyFastForTest(fast);
    await run;
    // الجافا بترد بعد المحرك في الاختبار ده: بنستنى ردّها.
    await Future<void>.delayed(const Duration(milliseconds: 60));

    final last = updates.last;
    expect(last.formats.length, 10, reason: 'صفوف الجافا هي الأحدث');
    expect(last.subtitles.length, 1, reason: 'الترجمة اتشالت');
    // فيه تركة على الشاشة، فالقايمة «متأكدين منها» بحق.
    expect(last.captionsChecked, isTrue);
  });

  test('الجافا لوحدها مابتقولش «اتأكدنا إن مفيش ترجمة»', () async {
    final updates = <MediaInfo>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: null,
      engine: (_) async => media(formats: const <FormatOption>[]),
      fast: (_) async => null,
      native: (_) async => media(
        formats: <FormatOption>[
          const FormatOption(
            id: 'n1',
            label: '720p',
            sub: 'mp4',
            kind: FormatKind.video,
            playUrl: 'https://v/n1',
          ),
        ],
        captionsChecked: true,
      ),
      onUpdate: updates.add,
    );
    await session.run();
    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(updates.last.formats.length, 1);
    expect(
      updates.last.captionsChecked,
      isFalse,
      reason: 'قارئ الجافا مابيقراش الترجمات، فماينفعش يأكد إن مفيش',
    );
  });
}
