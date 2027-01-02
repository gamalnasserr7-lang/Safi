import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/player_logic.dart';

void main() {
  group('الوقت', () {
    test('أقل من ساعة: mm:ss', () {
      expect(playerClock(Duration.zero), '0:00');
      expect(playerClock(const Duration(seconds: 5)), '0:05');
      expect(playerClock(const Duration(minutes: 1, seconds: 9)), '1:09');
      expect(playerClock(const Duration(minutes: 59, seconds: 59)), '59:59');
    });

    test('ساعة أو أكتر: h:mm:ss', () {
      expect(playerClock(const Duration(hours: 1)), '1:00:00');
      expect(playerClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
          '1:02:03');
      expect(playerClock(const Duration(hours: 12, minutes: 5)), '12:05:00');
    });

    test('وقت سالب بيتحسب صفر مش سالب', () {
      expect(playerClock(const Duration(seconds: -4)), '0:00');
    });
  });

  group('السرعة', () {
    test('اللفة 0.5 ← 2 وبترجع لأول واحدة', () {
      expect(nextSpeed(0.5), 0.75);
      expect(nextSpeed(1), 1.25);
      expect(nextSpeed(2), 0.5);
      expect(nextSpeed(0.9), 1, reason: 'سرعة مش في القايمة بترجع لـ1');
    });

    test('الشكل على الزرار', () {
      expect(speedLabel(1), '1X');
      expect(speedLabel(0.5), '0.5X');
      expect(speedLabel(1.25), '1.25X');
      expect(speedLabel(2), '2X');
    });
  });

  group('التكرار', () {
    test('اللفة مقفول ← 1 ← الكل ← مقفول', () {
      expect(nextRepeat(PlayerRepeat.off), PlayerRepeat.one);
      expect(nextRepeat(PlayerRepeat.one), PlayerRepeat.all);
      expect(nextRepeat(PlayerRepeat.all), PlayerRepeat.off);
    });

    test('المؤشر', () {
      expect(repeatLabel(PlayerRepeat.off), '');
      expect(repeatLabel(PlayerRepeat.one), '1');
      expect(repeatLabel(PlayerRepeat.all), 'الكل');
    });

    test('آخر المقطع: كل وضع ليه نتيجة مختلفة', () {
      expect(onTrackEnded(PlayerRepeat.off), EndOfTrack.stop);
      expect(onTrackEnded(PlayerRepeat.one), EndOfTrack.replaySame);
      expect(onTrackEnded(PlayerRepeat.all), EndOfTrack.nextTrack);
    });
  });

  group('الصوت', () {
    test('الكتم بيسيب المستوى والفك بيرجّعه زي ما كان', () {
      const state = VolumeState(level: 0.35);
      final muted = state.toggled();
      expect(muted.muted, isTrue);
      expect(muted.effective, 0);
      final back = muted.toggled();
      expect(back.muted, isFalse);
      expect(back.level, closeTo(0.35, 0.0001), reason: 'مش بيرجع 1.0');
    });

    test('الفك من غير مستوى معروف بيرجّع مستوى مسموع', () {
      final back = const VolumeState(level: 0, muted: true).toggled();
      expect(back.effective, greaterThan(0));
    });

    test('تغيير المستوى بيفك الكتم', () {
      final state = const VolumeState(level: 0.2, muted: true).withLevel(0.8);
      expect(state.muted, isFalse);
      expect(state.effective, closeTo(0.8, 0.0001));
    });
  });

  group('التالي/السابق', () {
    test('في النص: بيتحرك عادي', () {
      expect(stepTrack(1, 1, 3, repeatAll: false), 2);
      expect(stepTrack(1, -1, 3, repeatAll: false), 0);
    });

    test('على الحد من غير تكرار: مفيش حركة والزرار بيتقفل', () {
      expect(stepTrack(0, -1, 3, repeatAll: false), isNull);
      expect(stepTrack(2, 1, 3, repeatAll: false), isNull);
      expect(trackStepDisabled(0, -1, 3, repeatAll: false), isTrue);
      expect(trackStepDisabled(1, -1, 3, repeatAll: false), isFalse);
    });

    test('مع تكرار الكل: بيلف للطرف التاني', () {
      expect(stepTrack(0, -1, 3, repeatAll: true), 2);
      expect(stepTrack(2, 1, 3, repeatAll: true), 0);
      expect(trackStepDisabled(0, -1, 3, repeatAll: true), isFalse);
    });

    test('قايمة فاضية: مفيش حركة', () {
      expect(stepTrack(0, 1, 0, repeatAll: true), isNull);
    });
  });

  group('الخروج والصوت في الخلفية', () {
    test('بيوقف بس لما الخلفية والـPiP الاتنين مقفولين', () {
      expect(shouldPauseOnBackground(backgroundAudio: false, pipActive: false),
          isTrue);
      expect(shouldPauseOnBackground(backgroundAudio: true, pipActive: false),
          isFalse);
      expect(shouldPauseOnBackground(backgroundAudio: false, pipActive: true),
          isFalse);
      expect(shouldPauseOnBackground(backgroundAudio: true, pipActive: true),
          isFalse);
    });
  });

  group('شريط الأدوات', () {
    test('بيختفي بعد ٣ ثواني وهو شغّال', () {
      expect(
        overlayVisible(
          visible: true,
          locked: false,
          playing: true,
          sinceInteraction: const Duration(seconds: 2),
        ),
        isTrue,
      );
      expect(
        overlayVisible(
          visible: true,
          locked: false,
          playing: true,
          sinceInteraction: const Duration(seconds: 4),
        ),
        isFalse,
      );
    });

    test('واقف أو مقفول: الحالة بتحكم', () {
      expect(
        overlayVisible(
          visible: false,
          locked: false,
          playing: false,
          sinceInteraction: const Duration(seconds: 9),
        ),
        isTrue,
        reason: 'واقف = الشريط ظاهر دايمًا',
      );
      expect(
        overlayVisible(
          visible: true,
          locked: true,
          playing: false,
          sinceInteraction: Duration.zero,
        ),
        isFalse,
        reason: 'قفل = مفيش شريط',
      );
    });
  });

  group('وضع الصورة', () {
    test('اللفة معتدل ← احتواء ← ملء ← تقريب', () {
      expect(nextFit(VideoFit.moderate), VideoFit.contain);
      expect(nextFit(VideoFit.contain), VideoFit.cover);
      expect(nextFit(VideoFit.cover), VideoFit.fill);
      expect(nextFit(VideoFit.fill), VideoFit.moderate);
      expect(fitLabel(VideoFit.moderate), 'معتدل');
      expect(fitLabel(VideoFit.cover), 'ملء');
    });
  });

  group('backgroundAudioRoute', () {
    test('واقف: مفيش قرار', () {
      expect(
        backgroundAudioRoute(
          backgroundAudio: true,
          pipActive: false,
          playing: false,
          serviceReady: true,
        ),
        BackgroundAudioRoute.nothing,
      );
    });

    test('صوت الخلفية مقفول: بنوقف زي الأول', () {
      expect(
        backgroundAudioRoute(
          backgroundAudio: false,
          pipActive: false,
          playing: true,
          serviceReady: true,
        ),
        BackgroundAudioRoute.pauseEngine,
      );
    });

    test('مفتوح والخدمة متاحة: الصوت بيتسلّم للخدمة', () {
      expect(
        backgroundAudioRoute(
          backgroundAudio: true,
          pipActive: false,
          playing: true,
          serviceReady: true,
        ),
        BackgroundAudioRoute.handOffToService,
      );
    });

    test('صورة في صورة: الـengine بيكمّل، مفيش تسليم', () {
      expect(
        backgroundAudioRoute(
          backgroundAudio: true,
          pipActive: true,
          playing: true,
          serviceReady: true,
        ),
        BackgroundAudioRoute.keepEngine,
      );
    });

    test('الخدمة مش متاحة: مانوقفش الصوت اللي شغّال', () {
      expect(
        backgroundAudioRoute(
          backgroundAudio: true,
          pipActive: false,
          playing: true,
          serviceReady: false,
        ),
        BackgroundAudioRoute.keepEngine,
      );
    });
  });
}
