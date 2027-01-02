/// شريط المشغّل الأفقي: نفس الصورة اللي المستخدم باعتها مرجع.
///
/// الترتيب (زي ما هو مكتوب في الطلب، من فوق لتحت):
///   - فوق: ⋮ على الشمال، جنبه شرايتين CC و HD، والعنوان في نص الشمال
///     (ميل للناحية اليمين)، وسهم الرجوع على أقصى اليمين.
///   - حافة اليمين: عمود أزرار مدوّرة — 1X، سماعة، كتم، تدوير، ومؤقّت النوم.
///   - تحت: الوقت الجاري، شريط السحب بعرض الشاشة، والوقت الكلي (في
///     [PlayerSeekBar] نفسه).
///   - السطر الأخير من الشمال لليمين: وضع الصورة، السرعة، -١٠، اللي قبله،
///     التشغيل الكبير، اللي بعده، +١٠، والقفل على أقصى اليمين.
///
/// الرأسي مالمسناهوش: الشاشة بتختار الودجت ده في الأفقي بس، والرأسي زي ما
/// هو بالحرف.
///
/// القرارات (سرعة، تكرار، قفل) بتفضل في `player_logic` والشاشة؛ الودجت هنا
/// بيرسم ويبلّغ، زي باقي أدوات المشغّل.
library;

import 'package:material_ui/material_ui.dart';

import '../services/player_logic.dart';
import '../theme/app_theme.dart';
import 'player_controls.dart';

/// قيمة القايمة معناها «اقفل مؤقّت النوم»؛ أي رقم = دقايق.
const int kSleepOff = 0;

class PlayerLandscapeControls extends StatelessWidget {
  const PlayerLandscapeControls({
    super.key,
    required this.title,
    required this.playing,
    required this.position,
    required this.duration,
    required this.onSeek,
    required this.onPlayPause,
    required this.onClose,
    required this.speed,
    required this.onSpeed,
    required this.volume,
    required this.onMute,
    required this.onRotate,
    required this.locked,
    required this.onLock,
    required this.sleepRemaining,
    required this.onSleepTimer,
    this.quality,
    this.onPrev,
    this.onNext,
    this.onFit,
    this.onTracks,
    this.trackLabel,
    this.noTracks = false,
    this.backgroundAudio = false,
    this.onBackgroundAudio,
    this.onPip,
    this.onQueue,
    this.repeat,
    this.onRepeat,
    this.tapSeekSeconds = 0,
    this.onTapSeekSeconds,
    this.trackError,
    this.onRetryTrack,
    this.loadingTrack = false,
  });

  final String title;
  final String? quality;
  final bool playing;
  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onPlayPause;
  final VoidCallback onClose;
  final double speed;
  final VoidCallback onSpeed;
  final VolumeState volume;
  final VoidCallback onMute;
  final VoidCallback? onRotate;
  final bool locked;
  final VoidCallback onLock;

  /// الوقت الباقي من مؤقّت النوم، أو null لو مقفول.
  final Duration? sleepRemaining;
  final ValueChanged<Duration?> onSleepTimer;

  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onFit;
  final VoidCallback? onTracks;
  final String? trackLabel;
  final bool noTracks;
  final bool backgroundAudio;
  final VoidCallback? onBackgroundAudio;
  final VoidCallback? onPip;
  final VoidCallback? onQueue;
  final PlayerRepeat? repeat;
  final VoidCallback? onRepeat;
  final int tapSeekSeconds;
  final ValueChanged<int>? onTapSeekSeconds;
  final String? trackError;
  final VoidCallback? onRetryTrack;
  final bool loadingTrack;

  static const double _edge = 10;
  static const double _roundSize = 44;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return Stack(
      children: <Widget>[
        // تدرّج خفيف فوق وتحت: الكلام والأزرار بيتقروا على أي إطار فاتح.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 96,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Colors.black.withValues(alpha: 0.55),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 200,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: <Color>[
                    Colors.black.withValues(alpha: 0.72),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        // ---- السطر العلوي ----
        // الترتيب بالشكل اللي في المرجع (شمال ← يمين) مش بترتيب الواجهة
        // العربية: ⋮ وCC وHD على الشمال، والعنوان في النص، والرجوع على
        // اليمين. العنوان نفسه بيفضل عربي RTL جوّه الـText.
        Positioned(
          left: 12,
          right: 12,
          top: 6 + padding.top,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: <Widget>[
                _overflowMenu(),
                const SizedBox(width: 2),
                _pill(
                  key: const ValueKey<String>('player-cc'),
                  label: 'CC',
                  active: onTracks != null,
                  onTap: onTracks,
                  tooltip: onTracks == null
                      ? (noTracks ? 'الفيديو ده مفيهوش ترجمة' : 'الترجمة')
                      : 'اختيار الترجمة',
                ),
                const SizedBox(width: 6),
                _pill(
                  key: const ValueKey<String>('player-hd'),
                  label: 'HD',
                  active: quality != null && quality!.isNotEmpty,
                  tooltip: quality == null || quality!.isEmpty
                      ? 'الجودة'
                      : 'الجودة: $quality',
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: SafiText.label,
                      ),
                      if (quality != null && quality!.isNotEmpty)
                        Text(
                          quality!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SafiText.meta.copyWith(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: const ValueKey<String>('player-landscape-back'),
                  onPressed: onClose,
                  icon: const Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                  tooltip: 'رجوع',
                ),
              ],
            ),
          ),
        ),
        // ---- عمود حافة اليمين ----
        Positioned(
          right: _edge,
          top: 0,
          bottom: 0,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _round(
                  key: const ValueKey<String>('player-speed'),
                  label: speedLabel(speed),
                  onTap: onSpeed,
                  tooltip: 'سرعة التشغيل',
                ),
                const SizedBox(height: 8),
                if (onBackgroundAudio != null) ...<Widget>[
                  _round(
                    key: const ValueKey<String>('player-bg-audio'),
                    icon: Icons.headphones_rounded,
                    active: backgroundAudio,
                    onTap: onBackgroundAudio!,
                    tooltip: backgroundAudio
                        ? 'الصوت بيكمل والشاشة مقفولة'
                        : 'تشغيل الصوت في الخلفية',
                  ),
                  const SizedBox(height: 8),
                ],
                _round(
                  key: const ValueKey<String>('player-mute'),
                  icon: volume.muted
                      ? Icons.volume_off_rounded
                      : (volume.level < 0.5
                          ? Icons.volume_down_rounded
                          : Icons.volume_up_rounded),
                  onTap: onMute,
                  tooltip: volume.muted ? 'تشغيل الصوت' : 'كتم الصوت',
                ),
                const SizedBox(height: 8),
                _round(
                  key: const ValueKey<String>('player-rotate'),
                  icon: Icons.screen_rotation_rounded,
                  onTap: onRotate,
                  tooltip: 'تدوير الشاشة',
                ),
                const SizedBox(height: 8),
                _sleepTimer(),
              ],
            ),
          ),
        ),
        // ---- تحت: الشريط والسطر الأخير ----
        Positioned(
          left: 12,
          right: 12,
          bottom: 16 + padding.bottom,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // الوقت الجاري، الشريط بعرض الشاشة، والوقت الكلي.
              PlayerSeekBar(
                position: position,
                duration: duration,
                onSeek: onSeek,
              ),
              const SizedBox(height: 2),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: <Widget>[
                    _square(
                      key: const ValueKey<String>('player-fit'),
                      icon: Icons.aspect_ratio_rounded,
                      onTap: onFit,
                      tooltip: 'وضع الصورة',
                    ),
                    const SizedBox(width: 6),
                    _textButton(
                      key: const ValueKey<String>('player-speed-label'),
                      label: speedLabel(speed),
                      onTap: onSpeed,
                      tooltip: 'سرعة التشغيل',
                    ),
                    const Spacer(),
                    _round(
                      key: const ValueKey<String>('player-back-10'),
                      icon: Icons.replay_10_rounded,
                      onTap: () => _seekBy(-10),
                      tooltip: '١٠ ثواني لورا',
                      size: 40,
                    ),
                    _round(
                      key: const ValueKey<String>('player-prev'),
                      icon: Icons.skip_previous_rounded,
                      onTap: onPrev,
                      tooltip: 'اللي قبله',
                      size: 44,
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 62,
                      height: 62,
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
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 34,
                              color: const Color(0xFF1A1206),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _round(
                      key: const ValueKey<String>('player-next'),
                      icon: Icons.skip_next_rounded,
                      onTap: onNext,
                      tooltip: 'اللي بعده',
                      size: 44,
                    ),
                    _round(
                      key: const ValueKey<String>('player-forward-10'),
                      icon: Icons.forward_10_rounded,
                      onTap: () => _seekBy(10),
                      tooltip: '١٠ ثواني لقدام',
                      size: 40,
                    ),
                    const Spacer(),
                    _square(
                      key: const ValueKey<String>('player-lock-bottom'),
                      icon: locked
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      active: locked,
                      onTap: onLock,
                      tooltip: locked ? 'فتح اللمس' : 'قفل اللمس',
                    ),
                  ],
                ),
              ),
              // سطر الترجمة (فشل/تحميل) زي ما هو في الرأسي: مالوش مكان في
              // المرجع، ومش من حقنا نخرّس رسالة فشل.
              if (trackError != null || loadingTrack)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          trackError ?? 'بيحمّل الترجمة…',
                          style: SafiText.meta,
                          textAlign: TextAlign.end,
                        ),
                      ),
                      if (trackError != null)
                        TextButton(
                          onPressed: onRetryTrack,
                          child: Text(
                            'جرّب تاني',
                            style: SafiText.meta.copyWith(
                              color: SafiColors.gold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _seekBy(int seconds) {
    var target = position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    onSeek(target);
  }

  /// ⋮: كل اللي مالوش مكان في المرجع، وبيفضل شغّال زي ما كان: التكرار،
  /// تخطي اللمس، صورة في صورة، والقايمة.
  Widget _overflowMenu() {
    final entries = <PopupMenuEntry<int>>[];
    if (onRepeat != null) {
      entries.add(
        PopupMenuItem<int>(
          value: 1,
          child: Row(
            children: <Widget>[
              const Icon(Icons.repeat_rounded, size: 18),
              const SizedBox(width: 8),
              Text('التكرار: ${repeat == null ? 'مقفول' : repeatLabel(repeat!)}'),
            ],
          ),
        ),
      );
    }
    if (onTapSeekSeconds != null) {
      entries.add(
        PopupMenuItem<int>(
          value: 2,
          child: Row(
            children: <Widget>[
              Icon(
                tapSeekSeconds > 0
                    ? Icons.fast_forward_rounded
                    : Icons.fast_forward_outlined,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                tapSeekSeconds > 0
                    ? 'تخطي اللمس: $tapSeekSeconds ثانية'
                    : 'تخطي اللمس: مقفول',
              ),
            ],
          ),
        ),
      );
    }
    if (onPip != null) {
      entries.add(
        const PopupMenuItem<int>(
          value: 3,
          child: Row(
            children: <Widget>[
              Icon(Icons.picture_in_picture_alt_rounded, size: 18),
              SizedBox(width: 8),
              Text('صورة في صورة'),
            ],
          ),
        ),
      );
    }
    if (onQueue != null) {
      entries.add(
        const PopupMenuItem<int>(
          value: 4,
          child: Row(
            children: <Widget>[
              Icon(Icons.playlist_play_rounded, size: 18),
              SizedBox(width: 8),
              Text('القايمة'),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      width: _roundSize,
      height: _roundSize,
      child: PopupMenuButton<int>(
        key: const ValueKey<String>('player-overflow'),
        tooltip: 'المزيد',
        icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
        onSelected: (value) {
          switch (value) {
            case 1:
              onRepeat?.call();
            case 2:
              // نفس اختيارات الشريحة القديمة: مقفول/٥/١٠/١٥/٣٠.
              onTapSeekSeconds!(
                switch (tapSeekSeconds) {
                  0 => 5,
                  5 => 10,
                  10 => 15,
                  15 => 30,
                  _ => 0,
                },
              );
            case 3:
              onPip?.call();
            case 4:
              onQueue?.call();
          }
        },
        itemBuilder: (context) => entries,
      ),
    );
  }

  /// مؤقّت النوم: بيفتح قايمة مدد، وبعدها بيعرض الوقت الباقي تنازليًا.
  /// الوصول للصفر بيقفل المشغّل — القرار ده في الشاشة، الودجت بيبلّغ بس.
  Widget _sleepTimer() {
    final remaining = sleepRemaining;
    final running = remaining != null;
    return SizedBox(
      height: _roundSize,
      child: PopupMenuButton<int>(
        key: const ValueKey<String>('player-sleep-timer'),
        tooltip: running ? 'مؤقّت النوم: باقي ${playerClock(remaining)}' : 'مؤقّت النوم',
        onSelected: (minutes) {
          onSleepTimer(
            minutes == kSleepOff ? null : Duration(minutes: minutes),
          );
        },
        itemBuilder: (context) => const <PopupMenuEntry<int>>[
          PopupMenuItem<int>(value: kSleepOff, child: Text('مقفول')),
          PopupMenuItem<int>(value: 5, child: Text('٥ دقايق')),
          PopupMenuItem<int>(value: 10, child: Text('١٠ دقايق')),
          PopupMenuItem<int>(value: 15, child: Text('١٥ دقيقة')),
          PopupMenuItem<int>(value: 30, child: Text('٣٠ دقيقة')),
          PopupMenuItem<int>(value: 45, child: Text('٤٥ دقيقة')),
          PopupMenuItem<int>(value: 60, child: Text('ساعة')),
        ],
        child: Center(
          child: running
              ? Container(
                  key: const ValueKey<String>('player-sleep-remaining'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: SafiColors.gold.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Text(
                    playerClock(remaining),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: SafiColors.gold,
                      fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                    ),
                  ),
                )
              : const Icon(
                  Icons.bedtime_outlined,
                  color: Colors.white,
                  size: 22,
                ),
        ),
      ),
    );
  }

  /// زرار مدوّر على حافة الشاشة.
  Widget _round({
    required Key key,
    required String tooltip,
    IconData? icon,
    String? label,
    bool active = false,
    VoidCallback? onTap,
    double size = _roundSize,
  }) {
    final color = onTap == null
        ? Colors.white24
        : (active ? SafiColors.gold : Colors.white);
    return SizedBox(
      width: size,
      height: size,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          key: key,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(
            child: label != null
                ? Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  )
                : Icon(icon, size: size * 0.52, color: color),
          ),
        ),
      ),
    );
  }

  /// زرار مربّع صغير (وضع الصورة والقفل): حواف مدوّرة خفيفة.
  Widget _square({
    required Key key,
    required IconData icon,
    required String tooltip,
    VoidCallback? onTap,
    bool active = false,
  }) {
    return SizedBox(
      width: 40,
      height: 40,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Icon(
            icon,
            size: 21,
            color: active ? SafiColors.gold : Colors.white,
          ),
        ),
      ),
    );
  }

  /// نص صغير بيدوس (سرعة التشغيل في السطر الأخير).
  Widget _textButton({
    required Key key,
    required String label,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  /// شريحة فوق (CC وHD).
  Widget _pill({
    required Key key,
    required String label,
    bool active = false,
    VoidCallback? onTap,
    String? tooltip,
  }) {
    final color = active ? SafiColors.gold : Colors.white70;
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.9), width: 1.4),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
