import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/probe_session.dart';

/// صفوف الجافا بتظهر على الشاشة من غير ما تستنى المحرك.
///
/// ده اللي بيخلّي الشيت مايبقاش بطيء: المحرك ممكن يقعد ٧ ثواني ويفشل، والصفوف
/// لازم تكون على الشاشة قبل كده.
void main() {
  MediaInfo rows(int count) => MediaInfo(
        title: 'فيديو',
        uploader: 'قناة',
        source: 'youtube',
        durationSeconds: 60,
        formats: List<FormatOption>.generate(
          count,
          (i) => FormatOption(
            id: 'v$i',
            label: '${360 + i * 360}p',
            sub: 'mp4',
            kind: FormatKind.video,
            playUrl: 'https://v/$i',
          ),
        ),
      );

  test('صفوف الجافا تتنشر قبل ما المحرك يرد', () async {
    final engineDone = Completer<MediaInfo>();
    final updates = <int>[];

    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: null,
      engine: (_) => engineDone.future,
      fast: (_) async => null,
      native: (_) async => rows(3),
      onUpdate: (media) => updates.add(media.formats.length),
    );

    unawaited(session.run());
    await Future<void>.delayed(const Duration(milliseconds: 30));

    // الشاشة عندها الصفوف والمحرك لسه ماردّش.
    expect(updates, isNotEmpty, reason: 'مفيش تحديث قبل المحرك');
    expect(updates.first, 3);

    engineDone.complete(rows(3));
    await Future<void>.delayed(const Duration(milliseconds: 30));
  });

  test('لو InnerTube سبق بصفوف، الجافا مايتنزّلش بعدد أقل', () async {
    final updates = <int>[];
    final session = ProbeSession(
      url: 'https://youtu.be/x',
      videoId: null,
      engine: (_) async => rows(5),
      fast: (_) async => null,
      native: (_) async => rows(2),
      onUpdate: (media) => updates.add(media.formats.length),
    );
    await session.run();
    expect(updates.last, 5);
  });
}
