/// شريط الأدوات حوالين الفيديو: بيختفي لوحده وهو شغّال، وبيظهر بلمسة،
/// وبيتقفل بقفل لمس عشان الإيد ما تلمسش حاجة بالغلط وقت المشاهدة.
///
/// القرار كله في `playerVisible` / `overlayVisible` في `services/player_logic`
/// — الودجت ده بيحرّك المؤقّت ويرسم.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../services/player_logic.dart';
import '../theme/app_theme.dart';


/// مسافة الترجمة والشريط مخفي: قريبة من حافة الصورة زي يوتيوب.
const double _captionIdle = 40;

class PlayerChrome extends StatefulWidget {
  const PlayerChrome({
    super.key,
    required this.child,
    required this.playing,
    required this.overlay,
    this.alwaysOnTop,
    this.tapSeek,
    this.onTapSeek,
    this.locked = false,
    this.onLocked,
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
  ) overlay;

  /// حاجة بتفضل ظاهرة حتى والشريط مخفي — الترجمة. مكانها فوق منطقة
  /// الشريط بمسافة ثابتة، مش جوّاه: قبل كده كانت بتختفي معاه.
  final Widget? alwaysOnTop;

  /// ثواني القفزة لما يدوس على جنب الفيديو. صفر/فاضي = الميزة مقفولة،
  /// واللمسة العادية بتظهر/تخفي الشريط زي الأول.
  final int? tapSeek;

  /// بينفّذ القفزة: سالب لورا، موجب لقدام.
  final ValueChanged<int>? onTapSeek;

  final bool locked;
  final ValueChanged<bool>? onLocked;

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
        // الترجمة والشريط مخفي: قريبة من تحت زي يوتيوب. والشريط ظاهر
        // بتبقى جوّه مجموعة الأدوات نفسها (شاشة المشغّل بتحطها فوق شريط
        // التقدّم)، فمسافتها مابتتحسبش هنا ومستحيل تطلع في نص الصورة.
        if (widget.alwaysOnTop != null)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            left: 52,
            right: 20,
            bottom: _captionIdle,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: visible ? 0 : 1,
                child: widget.alwaysOnTop!,
              ),
            ),
          ),
        // جنب الفيديو: قفزة لورا أو لقدام. فوق طبقة اللمسة العادية عشان
        // تاخد اللمسة قبلها، وتحت الأدوات عشان الزراير تفضل قابلة للدوس.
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
                widget.onTapSeek?.call(-(widget.tapSeek ?? 0));
                _schedule();
              },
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
                widget.onTapSeek?.call(widget.tapSeek ?? 0);
                _schedule();
              },
            ),
          ),
        ],
        if (visible) widget.overlay(context, visible, _locked, _wake),
        // زرار القفل بيفضل ظاهر وهو مقفول، وإلا مفيش طريقة تفتحه تاني.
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
