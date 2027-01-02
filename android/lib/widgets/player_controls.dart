/// شريط التحكّم في المشغّل: الشريط (مع فقاعة الوقت وقت السحب)، والساعة على
/// الطرفين، والزرار الوسطاني، والسرعة والتكرار والصوت ووضع الصورة، والتالي
/// والسابق.
///
/// القرارات كلها في `services/player_logic.dart`، والودجت بيرسمها وبيبلّغ.
library;

import 'package:material_ui/material_ui.dart';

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
    // الشريط والساعتين باتجاه واحد ثابت (LTR) زي كل مشغّلات الفيديو، حتى
    // في واجهة عربية: الوقت بيمشي من الشمال لليمين، والساعة الجارية على
    // الشمال والكلية على اليمين، والمقبض في نفس المكان اللي بيقولوه.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 30,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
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
      ),
    );
  }

  static const TextStyle _clockStyle = TextStyle(
    fontSize: 12,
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
    this.onRotate,
    this.onPrev,
    this.onNext,
    this.backgroundAudio = false,
    this.onBackgroundAudio,
    this.onTracks,
    this.trackLabel,
    this.noTracks = false,
    this.quality,
    this.tapSeekSeconds = 0,
    this.onTapSeekSeconds,
  });

  /// الجودة: كانت في الشريط العلوي بتاخد مكان العنوان، ومكانها هنا.
  final String? quality;

  /// تخطي باللمس: الاختيار من هنا كمان، مش أيقونة في الشريط العلوي.
  final int tapSeekSeconds;
  final ValueChanged<int>? onTapSeekSeconds;

  /// اختيار الترجمة: مكانه في السطر التاني مع باقي الأدوات الثانوية، مش
  /// فوق الشريط — كان بيزاحم الترجمة اللي بتتعرض على الفيديو.
  final VoidCallback? onTracks;
  final String? trackLabel;
  final bool noTracks;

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
  final VoidCallback? onRotate;

  /// null معناها «مفيش مكان تروح له»: الزرار بيتقفل بدل ما يدوس على لا شيء.
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    // سطر النقل: السابق/التشغيل (كبير ودهبي)/التالي. الباقي كله أدوات
    // ثانوية في سطرين تحته، عشان التسلسل يبان: التشغيل أول حاجة العين
    // تلاقيها.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _roundButton(
              key: const ValueKey<String>('player-prev'),
              icon: Icons.skip_previous_rounded,
              onTap: onPrev,
              tooltip: 'اللي قبله',
            ),
            const SizedBox(width: 18),
            SizedBox(
              width: 64,
              height: 64,
              child: Material(
                color: SafiColors.gold,
                shape: const CircleBorder(),
                child: InkWell(
                  key: const ValueKey<String>('player-play'),
                  customBorder: const CircleBorder(),
                  onTap: onPlayPause,
                  child: Tooltip(
                    message: playing ? 'إيقاف مؤقت' : 'تشغيل',
                    child: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 34,
                      color: const Color(0xFF1A1206),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 18),
            _roundButton(
              key: const ValueKey<String>('player-next'),
              icon: Icons.skip_next_rounded,
              onTap: onNext,
              tooltip: 'اللي بعده',
            ),
          ],
        ),
        const SizedBox(height: 4),
        // سطر أدوات واحد: الترجمة، السرعة، التكرار، الصوت، وضع الصورة، ولمس.
        // سطرين كانوا بياكلوا تلت الصورة، والهدف إن الفيديو يبقى أكبر.
        _chipRow(<Widget>[
          if (onTracks != null)
            _chip(
              key: const ValueKey<String>('player-tracks'),
              label: trackLabel ?? 'ترجمة',
              icon: Icons.subtitles_outlined,
              active: true,
              onTap: onTracks!,
              tooltip: 'اختيار الترجمة',
            )
          else if (noTracks)
            _chip(
              key: const ValueKey<String>('player-no-tracks'),
              label: 'مفيش ترجمة',
              icon: Icons.subtitles_off_outlined,
              onTap: () {},
              tooltip: 'الفيديو ده مفيهوش ترجمة',
            ),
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
            key: const ValueKey<String>('player-rotate'),
            icon: Icons.screen_rotation_rounded,
            onTap: onRotate ?? () {},
            tooltip: 'تدوير الشاشة',
          ),
          if (onTapSeekSeconds != null)
            PopupMenuButton<int>(
              key: const ValueKey<String>('player-tap-seek'),
              tooltip: 'تخطي باللمس',
              initialValue: tapSeekSeconds,
              onSelected: onTapSeekSeconds!,
              itemBuilder: (context) => const <PopupMenuEntry<int>>[
                PopupMenuItem<int>(value: 0, child: Text('مقفول')),
                PopupMenuItem<int>(value: 5, child: Text('٥ ثواني')),
                PopupMenuItem<int>(value: 10, child: Text('١٠ ثواني')),
                PopupMenuItem<int>(value: 15, child: Text('١٥ ثانية')),
                PopupMenuItem<int>(value: 30, child: Text('٣٠ ثانية')),
              ],
              child: _chipFace(
                icon: tapSeekSeconds > 0
                    ? Icons.fast_forward_rounded
                    : Icons.fast_forward_outlined,
                // من غير رقم في الشريحة: الأرقام في جملة عربية بتترتب
                // غلط، والرقم الحالي مكتوب في القايمة نفسها.
                label: 'لمس',
                active: tapSeekSeconds > 0,
                // سهم صغير: الشريحة دي بتفتح قايمة، مش زرار بيفتح حاجة
                // واحدة — من غيره كانت بتتقري كأنها اسم.
                trailing: Icons.arrow_drop_down_rounded,
              ),
            ),
        ]),
      ],
    );
  }

  /// سطر أدوات: متمركز، وWrap عشان الخط الكبير ينزل سطر جوه السطر بدل ما
  /// يتقطع في الحافة.
  Widget _chipRow(List<Widget> children) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          runSpacing: 2,
          children: children,
        ),
      );

  /// زرار جانبي مدوّر: نفس مقاس اللمس في كل مرة، وبيبان باهت لو مفيش
  /// مكان يروح له بدل ما يتشال ويحرّك الصف.
  Widget _roundButton({
    required Key key,
    required IconData icon,
    required VoidCallback? onTap,
    required String tooltip,
  }) {
    final color = onTap == null ? Colors.white24 : Colors.white;
    return SizedBox(
      width: 48,
      height: 48,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          key: key,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Icon(icon, size: 30, color: color),
        ),
      ),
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
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: _chipFace(icon: icon, label: label, active: active),
      ),
    );
  }

  /// شكل الشريحة نفسه، من غير أي تفاعل: بيتشارك بين _chip وقائمة «لمس»
  /// عشان السطر يبقى بنفس الوزن البصري بالظبط.
  Widget _chipFace({
    IconData? icon,
    String? label,
    bool active = false,
    IconData? trailing,
  }) {
    final color = active ? SafiColors.gold : Colors.white70;
    return Container(
      constraints: const BoxConstraints(minHeight: 34, minWidth: 34),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) Icon(icon, size: 19, color: color),
          if (icon != null && label != null && label.isNotEmpty)
            const SizedBox(width: 4),
          if (label != null && label.isNotEmpty)
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          if (trailing != null)
            Icon(trailing, size: 18, color: color),
        ],
      ),
    );
  }
}
