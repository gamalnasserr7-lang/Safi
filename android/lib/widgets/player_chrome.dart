/// شريط الأدوات حوالين الفيديو: بيختفي لوحده وهو شغّال، وبيظهر بلمسة،
/// وبيتقفل بقفل لمس عشان الإيد ما تلمسش حاجة بالغلط وقت المشاهدة.
///
/// القرار كله في `playerVisible` / `overlayVisible` في `services/player_logic`
/// — الودجت ده بيحرّك المؤقّت ويرسم.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/player_logic.dart';
import '../theme/app_theme.dart';


/// مكان زرار القفل: الرأسي بيسيبه على الحافة الشمال على طول (زي ما كان)،
/// والأفقي بيرسمه في السطر الأخير من الشريط ويسيب الحافة فاضية — إلا وهو
/// مقفول، لأن ساعتها الشريط كله مخفي ومحتاج زرار يفتحه.
enum LockPlacement { always, onlyWhenLocked }

/// مسافة الترجمة والشريط مخفي: قريبة من حافة الصورة زي يوتيوب.
class PlayerChrome extends StatefulWidget {
  const PlayerChrome({
    super.key,
    required this.child,
    required this.playing,
    required this.overlay,
    this.alwaysOnTop,
    this.captionBottom = 40,
    this.tapSeek,
    this.onTapSeek,
    this.pipActive = false,
    this.locked = false,
    this.onLocked,
    this.lockPlacement = LockPlacement.always,
    this.autoHide = true,
    this.idle = playerOverlayIdle,
  });

  /// الفيديو نفسه: بيتحط تحت طبقة الأدوات.
  final Widget child;

  final bool playing;

  /// اللي بيتحكم في إظهاره/إخفائه. بياخد [visible] و[locked] و[wake]
  /// (نداء بيقول «فيه تفاعل، جدّد المؤقّت»).
  final Widget Function(
    BuildContext context,
    bool visible,
    bool locked,
    VoidCallback wake,
    VoidCallback toggleLock,
  ) overlay;

  /// حاجة بتفضل ظاهرة حتى والشريط مخفي — الترجمة. مكانها فوق منطقة
  /// الشريط بمسافة ثابتة، مش جوّاه: قبل كده كانت بتختفي معاه.
  final Widget? alwaysOnTop;

  /// مسافة الكابشن من تحت المساحة، محسوبة في شاشة المشغّل: ١٠.٥٪ من
  /// ارتفاع الإطار المعروض، نفس الهامش اللي بيظهر بيه. ثابتة في الحالتين
  /// (الشريط ظاهر أو مخفي) عشان الترجمة ماتنطّش لما الشريط يختفي.
  final double captionBottom;

  /// ثواني القفزة لما يدوس على جنب الفيديو. صفر/فاضي = الميزة مقفولة،
  /// واللمسة العادية بتظهر/تخفي الشريط زي الأول.
  final int? tapSeek;

  /// جوه النافذة المصغّرة: مفيش واجهة من عندنا، النظام بيرسم أزراره.
  final bool pipActive;

  /// بينفّذ القفزة: سالب لورا، موجب لقدام.
  final ValueChanged<int>? onTapSeek;

  final bool locked;
  final ValueChanged<bool>? onLocked;
  final LockPlacement lockPlacement;

  /// الإخفاء التلقائي بيتقفل في الاختبارات ولو المستخدم عايز الشريط ثابت.
  final bool autoHide;

  final Duration idle;

  @override
  State<PlayerChrome> createState() => _PlayerChromeState();
}

class _PlayerChromeState extends State<PlayerChrome> {
  bool _visible = true;
  bool _locked = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _locked = widget.locked;
    _schedule();
  }

  @override
  void didUpdateWidget(covariant PlayerChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _schedule();
    if (oldWidget.locked != widget.locked) {
      _locked = widget.locked;
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// اللمسة بترجّع الشريط وتجدّد المؤقّت. وهي مقفولة مابتلمسش حاجة —
  /// ده معنى القفل.
  void _wake() {
    if (_locked) return;
    if (!_visible) setState(() => _visible = true);
    _schedule();
  }

  /// المؤقّت هو اللي بيقرر الإخفاء، مش الساعة: الحساب بـ`DateTime.now()`
  /// جوه build كان بيخلي الشريط يفضل ظاهر في الاختبارات (الساعة الحقيقية
  /// مابتتحركش مع مؤقّت الاختبار) ويختفي متأخر في الواقع.
  void _schedule() {
    _timer?.cancel();
    if (!widget.autoHide) return;
    _timer = Timer(widget.idle, () {
      if (!mounted) return;
      if (_locked) return;
      if (!widget.playing) return;
      if (!_visible) return;
      setState(() => _visible = false);
    });
  }

  void _toggleLock() {
    final next = !_locked;
    setState(() {
      _locked = next;
      // القفل بيخفي الشريط فورًا، وفكه بيرجّعه.
      _visible = !next;
      });
    widget.onLocked?.call(next);
    _schedule();
  }

  /// قفزة بدوسة مزدوجة، وبتتجمع لو الدوسات ورا بعض في نفس الاتجاه.
  DateTime? _lastSeekAt;
  int _seekStreak = 0;

  void _seekBy(int seconds) {
    if (seconds == 0) return;
    // القفل بيمنع التقديم والتأخير فعلًا، مش بس بيخفي الشريط: الدوسة
    // المزدوجة على جنب الفيديو كانت بتوصل هنا وهي مقفولة، فالقفل كان
    // شكله قفل وبيقدّم الفيديو.
    if (_locked) return;
    final now = DateTime.now();
    final sameDirection = (_seekStreak > 0 && seconds > 0) ||
        (_seekStreak < 0 && seconds < 0);
    final quick = _lastSeekAt != null &&
        now.difference(_lastSeekAt!) < const Duration(milliseconds: 900);
    if (quick && sameDirection) {
      _seekStreak += seconds.sign.toInt();
    } else {
      _seekStreak = seconds.sign.toInt();
    }
    _lastSeekAt = now;
    // السقف ١٠ دوسات: بعد كده بيبقى سكرول، مش دوسة.
    final steps = _seekStreak.abs().clamp(1, 10);
    widget.onTapSeek?.call(seconds.sign.toInt() * steps * seconds.abs());
    _schedule();
  }

  @override
  Widget build(BuildContext context) {
    // القاعدة: مقفول = مخفي. واقف = ظاهر. شغّال = حسب المؤقّت.
    final visible = !_locked && (_visible || !widget.playing);
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        // لمسة على الفيديو: تظهر/تخفي الشريط. مقفولة = مفيش أي أثر.
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey<String>('player-tap-layer'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_locked) return;
              setState(() {
                _visible = !visible;
                          });
              _schedule();
            },
          ),
        ),
        // الترجمة ملزوقة في مكان واحد: نفس المسافة من تحت في الحالتين،
        // فمابتتحركش لما الشريط يظهر أو يختفي. المسافة جاية من شاشة
        // المشغّل محسوبة على إطار الفيديو نفسه (١٠.٥٪ من ارتفاعه).
        // في النافذة المصغّرة: صورة الفيديو بس. الترجمة المحروقة أو
        // الكابشن بتاعنا بيتحسبوا جزء من التطبيق، والنافذة المفروض تبان
        // فيديو مش تطبيق.
        if (widget.alwaysOnTop != null && !widget.pipActive)
          Positioned(
            left: 52,
            right: 20,
            bottom: widget.captionBottom,
            child: IgnorePointer(child: widget.alwaysOnTop!),
          ),
        // جنب الفيديو: قفزة لورا أو لقدام. فوق طبقة اللمسة العادية عشان
        // تاخد اللمسة قبلها، وتحت الأدوات عشان الزراير تفضل قابلة للدوس.
        // لمسة واحدة = إظهار/إخفاء الأدوات، مش قفزة. القفزة على الدوسة
        // المزدوجة بس: قبل كده أي لمسة في التلت اليمين أو الشمال كانت
        // بتنقّل الفيديو، والمستخدم كان بيتفاجئ إنه اتقدّم وهو عايز يشوف
        // الأدوات. الدوسات السريعة المتتالية بتتجمع.
        if ((widget.tapSeek ?? 0) > 0) ...[
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: MediaQuery.sizeOf(context).width / 3,
            child: GestureDetector(
              key: const ValueKey<String>('player-seek-back'),
              behavior: HitTestBehavior.translucent,
              onTap: () {
                if (_locked) return;
                setState(() => _visible = !_visible);
                _schedule();
              },
              onDoubleTap: () => _seekBy(-(widget.tapSeek ?? 0)),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: MediaQuery.sizeOf(context).width / 3,
            child: GestureDetector(
              key: const ValueKey<String>('player-seek-forward'),
              behavior: HitTestBehavior.translucent,
              onTap: () {
                if (_locked) return;
                setState(() => _visible = !_visible);
                _schedule();
              },
              onDoubleTap: () => _seekBy(widget.tapSeek ?? 0),
            ),
          ),
        ],
        if (visible && !widget.pipActive)
          widget.overlay(context, visible, _locked, _wake, _toggleLock),
        // زرار القفل بيفضل ظاهر وهو مقفول، وإلا مفيش طريقة تفتحه تاني.
        // في الأفقي مكانه السطر الأخير من الشريط، فالحافة بتفضل فاضية
        // وهو مفتوح.
        if (widget.lockPlacement == LockPlacement.always || _locked)
        Positioned(
          left: 6,
          top: 0,
          bottom: 0,
          child: Center(
            child: IconButton(
              key: const ValueKey<String>('player-lock'),
              onPressed: _toggleLock,
              icon: Icon(
                _locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                color: _locked ? SafiColors.gold : Colors.white70,
                size: 20,
              ),
              tooltip: _locked ? 'فتح اللمس' : 'قفل اللمس',
            ),
          ),
        ),
      ],
    );
  }
}
