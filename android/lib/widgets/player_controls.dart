/// شريط التحكّم في المشغّل: الشريط (مع فقاعة الوقت وقت السحب)، والساعة على
/// الطرفين، والزرار الوسطاني، والسرعة والتكرار والصوت ووضع الصورة، والتالي
/// والسابق.
///
/// القرارات كلها في `services/player_logic.dart`، والودجت بيرسمها وبيبلّغ.
library;

import 'package:flutter/material.dart';

import '../services/player_logic.dart';
import '../theme/app_theme.dart';

class PlayerSeekBar extends StatefulWidget {
  const PlayerSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.bubbleKey = const ValueKey<String>('player-scrub-bubble'),
  });

  final Duration position;
  final Duration duration;

  /// بيتنادى مرة واحدة عند سيب الإصبع، مش مع كل حركة.
  final ValueChanged<Duration> onSeek;

  final Key bubbleKey;

  @override
  State<PlayerSeekBar> createState() => _PlayerSeekBarState();
}

class _PlayerSeekBarState extends State<PlayerSeekBar> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final total = widget.duration.inMilliseconds.toDouble();
    final current = widget.position.inMilliseconds.toDouble();
    final value = _dragging ?? (total <= 0 ? 0.0 : (current / total).clamp(0.0, 1.0));
    final shown = _dragging == null
        ? widget.position
        : Duration(milliseconds: (value * total).round());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 26,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                  activeTrackColor: SafiColors.gold,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: SafiColors.gold,
                ),
                child: Slider(
                  value: value,
                  onChangeStart: (next) => setState(() => _dragging = next),
                  onChanged: (next) => setState(() => _dragging = next),
                  onChangeEnd: (next) {
                    setState(() => _dragging = null);
                    if (total > 0) {
                      widget.onSeek(
                        Duration(milliseconds: (next * total).round()),
                      );
                    }
                  },
                ),
              ),
              // فقاعة الوقت: بتظهر بس وقت السحب، فوق الشريط، وبتقول الوقت
              // اللي هتروح له — مش الوقت الحالي.
              if (_dragging != null)
                Positioned(
                  top: 0,
                  child: Container(
                    key: widget.bubbleKey,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: SafiColors.gold.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      playerClock(shown),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // الساعة الحالية على الشمال والكلية على اليمين، جنب طرفي الشريط.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                playerClock(shown),
                key: const ValueKey<String>('player-clock-current'),
                style: _clockStyle,
              ),
              Text(
                playerClock(widget.duration),
                key: const ValueKey<String>('player-clock-total'),
                style: _clockStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const TextStyle _clockStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: Colors.white70,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );
}

/// أزرار التحكّم. كل زرار بيقول حالته (مقفول/شغّال) وبيرسمها، والقرار في
/// `player_logic`، فالودجت ده بيفضل غبي وقابل للاختبار.
class PlayerControlBar extends StatelessWidget {
  const PlayerControlBar({
    super.key,
    required this.playing,
    required this.onPlayPause,
    required this.speed,
    required this.onSpeed,
    required this.repeat,
    required this.onRepeat,
    required this.volume,
    required this.onMute,
    required this.fit,
    required this.onFit,
    this.onPrev,
    this.onNext,
    this.backgroundAudio = false,
    this.onBackgroundAudio,
  });

  /// الصوت يكمّل والشاشة مقفولة (زرار السماعة).
  final bool backgroundAudio;
  final VoidCallback? onBackgroundAudio;

  final bool playing;
  final VoidCallback onPlayPause;
  final double speed;
  final VoidCallback onSpeed;
  final PlayerRepeat repeat;
  final VoidCallback onRepeat;
  final VolumeState volume;
  final VoidCallback onMute;
  final VideoFit fit;
  final VoidCallback onFit;

  /// null معناها «مفيش مكان تروح له»: الزرار بيتقفل بدل ما يدوس على لا شيء.
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    // سطرين مقصودين بدل Row واحد: النقل في سطر (السابق/تشغيل/التالي)،
    // والباقي في سطر تحته. Row واحد كان بيفيض ١٦٣ بكسل على ٣٩٠، وWrap
    // واحد كان بيسيب شريحة لوحدها في سطر تالت ملزوق في حافة الشاشة.
    // السطر التاني Wrap عشان يكسر لوحده عند الخط الكبير.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
        IconButton(
          key: const ValueKey<String>('player-prev'),
          onPressed: onPrev,
          icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
          tooltip: 'اللي قبله',
        ),
        IconButton(
          key: const ValueKey<String>('player-play'),
          iconSize: 34,
          onPressed: onPlayPause,
          icon: Icon(
            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            color: Colors.white,
          ),
          tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل',
        ),
        IconButton(
          key: const ValueKey<String>('player-next'),
          onPressed: onNext,
          icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
          tooltip: 'اللي بعده',
        ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 2,
          children: [
        _chip(
          key: const ValueKey<String>('player-speed'),
          label: speedLabel(speed),
          onTap: onSpeed,
          tooltip: 'سرعة التشغيل',
        ),
        _chip(
          key: const ValueKey<String>('player-repeat'),
          label: repeatLabel(repeat),
          icon: switch (repeat) {
            PlayerRepeat.off => Icons.repeat_rounded,
            PlayerRepeat.one => Icons.repeat_one_rounded,
            PlayerRepeat.all => Icons.repeat_rounded,
          },
          active: repeat != PlayerRepeat.off,
          onTap: onRepeat,
          tooltip: 'التكرار',
        ),
        _chip(
          key: const ValueKey<String>('player-mute'),
          icon: volume.muted
              ? Icons.volume_off_rounded
              : (volume.level < 0.5
                  ? Icons.volume_down_rounded
                  : Icons.volume_up_rounded),
          onTap: onMute,
          tooltip: volume.muted ? 'تشغيل الصوت' : 'كتم الصوت',
        ),
        if (onBackgroundAudio != null)
          _chip(
            key: const ValueKey<String>('player-bg-audio'),
            icon: backgroundAudio
                ? Icons.headphones_rounded
                : Icons.headphones_outlined,
            active: backgroundAudio,
            onTap: onBackgroundAudio!,
            tooltip: backgroundAudio
                ? 'الصوت بيكمل والشاشة مقفولة'
                : 'تشغيل الصوت في الخلفية',
          ),
        _chip(
          key: const ValueKey<String>('player-fit'),
          label: fitLabel(fit),
          onTap: onFit,
          tooltip: 'وضع الصورة',
        ),
          ],
        ),
      ],
    );
  }

  Widget _chip({
    required Key key,
    required VoidCallback onTap,
    String? label,
    IconData? icon,
    bool active = false,
    String? tooltip,
  }) {
    final color = active ? SafiColors.gold : Colors.white;
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) Icon(icon, size: 19, color: color),
              if (icon != null && label != null && label.isNotEmpty)
                const SizedBox(width: 2),
              if (label != null && label.isNotEmpty)
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
