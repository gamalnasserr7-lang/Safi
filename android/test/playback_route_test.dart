import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/watch_prepare.dart';

/// مسار التشغيل: الستريم أساسي، والتنزيل احتياطي. الاختبارات دي بتثبت
/// إن مسار التنزيل مابيتنادىش لما الستريم بينجح، وإنه بيفضل متاح لما مفيش
/// ستريم أو لما الستريم يفشل.
void main() {
  FormatOption video(String id, {bool audio = false, String? url, int height = 720}) => FormatOption(
        id: id,
        label: '${height}p',
        sub: 'MP4',
        kind: FormatKind.video,
        height: height,
        formatId: id,
        hasAudio: audio,
        playUrl: url,
      );

  Future<(int stream, int prepare, int nothing)> run(List<FormatOption> formats) async {
    var streams = 0;
    var prepares = 0;
    var nothing = 0;
    await launchPlayback(
      formats: formats,
      onStream: (_) async => streams++,
      onPrepare: (_) async => prepares++,
      onNothing: () => nothing++,
    );
    return (streams, prepares, nothing);
  }

  test('مفيش جودة فيها صوت ومعاها رابط: مسار التنزيل بيشتغل', () async {
    final result = await run(<FormatOption>[video('137', url: 'https://x/v', height: 1080)]);
    expect(result.$2, 1);
    expect(result.$1, 0);
  });

  test('جودة صورة بس: مسار التنزيل بيشتغل', () async {
    final result = await run(<FormatOption>[video('248', height: 1080)]);
    expect(result.$2, 1);
  });

  test('رابط الصوت فاضي: مسار التنزيل بيشتغل', () async {
    final result = await run(<FormatOption>[
      video('22', audio: true, url: ''),
      video('18', audio: true, url: '   '),
    ]);
    expect(result.$2, 1);
    expect(result.$1, 0);
  });

  test('ستريم شغّال: مسار التنزيل مابيتنادىش خالص', () async {
    final result = await run(<FormatOption>[
      video('137', url: 'https://x/v', height: 1080),
      video('22', audio: true, url: 'https://x/a'),
    ]);
    expect(result.$1, 1, reason: 'الستريم هو اللي اتشغّل');
    expect(result.$2, 0, reason: 'ولا تنزيل ولا دمج');
    expect(result.$3, 0);
  });

  test('ستريم موجود: هدف التنزيل بيفضل محسوب للاحتياطي', () {
    // لو الستريم رجع 403 أو الرابط انتهى، المستخدم لسه عنده حاجة ينزّلها.
    final route = playbackRouteFor(<FormatOption>[
      video('137', url: 'https://x/v', height: 1080),
      video('22', audio: true, url: 'https://x/a'),
    ]);
    expect(route.isStream, isTrue);
    expect(route.prepare, isNotNull);
    expect(route.needsPrepare, isFalse, reason: 'القرار لسه للستريم');
  });

  test('مفيش أي فيديو: مفيش تشغيل ولا تنزيل، ورسالة', () async {
    final result = await run(<FormatOption>[
      const FormatOption(
        id: '140',
        label: 'صوت',
        sub: 'M4A',
        kind: FormatKind.audio,
        formatId: '140',
        hasAudio: true,
        playUrl: 'https://x/a',
      ),
    ]);
    expect(result.$1, 0);
    expect(result.$2, 0);
    expect(result.$3, 1);
  });

  test('بعد ما محاولات إعادة الاتصال تخلص: مسار التنزيل لسه متاح', () {
    // ده اللي بيضمن إن رسالة «نزّله وشوفه من المكتبة» ليها مسار فعلًا.
    final formats = <FormatOption>[
      video('22', audio: true, url: 'https://x/a'),
    ];
    final route = playbackRouteFor(formats);
    expect(route.prepare, isNotNull);
    expect(watchSourceFor(formats), isNotNull);
  });
}
