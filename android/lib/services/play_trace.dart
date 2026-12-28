import 'dart:math' as math;

import 'package:flutter/services.dart';

/// أثر تشغيل واحد: سطور بنفس الصيغة بالظبط، عشان الأرقام تتقرا آليًا.
///
/// الصيغة: `SAFI_PLAY trace=<id> event=<EVENT> elapsed_ms=<n> thread=<name> key=value`
///
/// الساعة هنا Stopwatch بتاع Dart (مونوتونيك، مش وقت النظام)، ومابنخلطش
/// أرقامها بأرقام أندرويد: كل عملية ليها ساعتها، والسطر بيقول ساعته إيه.
class PlayTrace {
  PlayTrace({DateTime Function()? clock}) : _wallClock = clock;

  static final PlayTrace instance = PlayTrace();

  final DateTime Function()? _wallClock;
  final Stopwatch _clock = Stopwatch();
  final List<String> _lines = <String>[];
  String? _traceId;
  int _sequence = 0;

  static const int _maxLines = 400;

  /// نفس قناة المحرك: مافيش قناة جديدة، ولو الجانب الأصلي مش موجود
  /// (اختبارات widgets) بنكمل عادي.
  static const MethodChannel _native = MethodChannel('safi/ytdlp');

  /// الساعة بتبدأ مع أول أثر، ومابتترجعش لصفر بين المحاولات عشان ترتيب
  /// المحاولات يفضل مفهوم.
  void _ensureClock() {
    if (!_clock.isRunning) _clock.start();
  }

  /// أثر جديد لمحاولة تشغيل. بيرجّع المعرّف عشان يتحط في السطور اللي بعده.
  String begin({String videoHash = '', String source = '', String playerId = ''}) {
    _ensureClock();
    final stamp = (_wallClock?.call() ?? DateTime.now()).microsecondsSinceEpoch;
    _traceId = 'p${stamp.toRadixString(36)}${(_sequence++).toRadixString(36)}';
    log(
      'PLAY_TAP',
      fields: <String, String>{
        'video': videoHash.isEmpty ? '-' : videoHash,
        'source': source.isEmpty ? '-' : source,
        'player': playerId.isEmpty ? '-' : playerId,
      },
    );
    _tellNative(_traceId!);
    return _traceId!;
  }

  /// بيبلّغ الجانب الأصلي بالمعرّف عشان سطوره تتجمع تحت نفس trace.
  void _tellNative(String id) {
    // من غير await: الأثر الداخلي مايستناش الجانب الأصلي، وأي فشل
    // (مفيش plugin في الاختبار) بيتبلع بدل ما يطلع كاستثناء غير ملتقط.
    _native.invokeMethod<void>('setPlayTraceId', <String, Object?>{'id': id}).catchError(
      (Object _) {},
    );
  }

  String? get traceId => _traceId;

  /// سطر واحد. أي قيمة فيها مسافات أو أسطر بتتنضف عشان الصيغة تفضل سطر واحد.
  void log(String event, {Map<String, String> fields = const <String, String>{}}) {
    _ensureClock();
    final id = _traceId ?? '-';
    final buffer = StringBuffer()
      ..write('SAFI_PLAY trace=')
      ..write(id)
      ..write(' event=')
      ..write(event)
      ..write(' elapsed_ms=')
      ..write(_clock.elapsedMilliseconds)
      ..write(' thread=dart clock=dart');
    fields.forEach((key, value) {
      final clean = value.replaceAll(RegExp(r'[\s=]+'), '_');
      if (clean.isEmpty) return;
      buffer
        ..write(' ')
        ..write(key)
        ..write('=')
        ..write(clean);
    });
    final line = buffer.toString();
    _lines.add(line);
    // نفس السطر بيتبعت للجانب الأصلي: سطور Dart وسطور Kotlin بيطلعوا في
    // تقرير واحد بنفس الـtrace بدل ما التقرير يورّي نص الصورة بس.
    _native.invokeMethod<void>('appendPlayTrace', <String, Object?>{'line': line}).catchError(
      (Object _) {},
    );
    if (_lines.length > _maxLines) {
      _lines.removeRange(0, _lines.length - _maxLines);
    }
  }

  /// الأثر كله كنص، من الأقدم للأحدث.
  String text() => _lines.join('\n');

  /// الأثر الحالي بس (آخر trace id).
  String currentText() {
    final id = _traceId;
    if (id == null) return '';
    return _lines.where((line) => line.contains('trace=$id ')).join('\n');
  }

  void clear() {
    _lines.clear();
    _traceId = null;
  }

  /// بصمة قصيرة لمعرّف الفيديو: مانسجّلش الرابط ولا الـid كامل.
  static String hashVideo(String? url) {
    final text = url ?? '';
    if (text.isEmpty) return '-';
    var hash = 0;
    for (var index = 0; index < text.length; index++) {
      hash = (hash * 31 + text.codeUnitAt(index)) & 0x7fffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0').substring(0, math.min(8, 8));
  }
}

/// أثر فحص الجودات والترجمات: مساحة منفصلة عن أثر التشغيل عشان مكسب في
/// واحدة مايخبّيش تراجع في التانية.
///
/// الصيغة: `SAFI_DISCOVERY trace=<id> area=<quality|subtitle> event=<EVENT> elapsed_ms=<n> thread=dart key=value`
class DiscoveryTrace {
  DiscoveryTrace();

  static final DiscoveryTrace instance = DiscoveryTrace();

  final Stopwatch _clock = Stopwatch();
  final List<String> _lines = <String>[];
  final Map<String, String> _current = <String, String>{};
  int _sequence = 0;

  static const int _maxLines = 600;

  void _ensureClock() {
    if (!_clock.isRunning) _clock.start();
  }

  /// بداية محاولة فحص لمنطقة معيّنة. بيرجّع المعرّف.
  String begin(String area, {String videoHash = '', String source = ''}) {
    _ensureClock();
    final id = 'd${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
        '${(_sequence++).toRadixString(36)}';
    _current[area] = id;
    log(
      area,
      '${area.toUpperCase()}_REQUEST_BEGIN',
      fields: <String, String>{
        'video': videoHash.isEmpty ? '-' : videoHash,
        'source': source.isEmpty ? '-' : source,
      },
      traceId: id,
    );
    return id;
  }

  String? traceIdFor(String area) => _current[area];

  /// سطر واحد. القيم بتتنضف زي أثر التشغيل بالظبط.
  void log(
    String area,
    String event, {
    Map<String, String> fields = const <String, String>{},
    String? traceId,
  }) {
    _ensureClock();
    final id = traceId ?? _current[area] ?? '-';
    final buffer = StringBuffer()
      ..write('SAFI_DISCOVERY trace=')
      ..write(id)
      ..write(' area=')
      ..write(area)
      ..write(' event=')
      ..write(event)
      ..write(' elapsed_ms=')
      ..write(_clock.elapsedMilliseconds)
      ..write(' thread=dart');
    fields.forEach((key, value) {
      final clean = value.replaceAll(RegExp(r'[\s=]+'), '_');
      if (clean.isEmpty) return;
      buffer
        ..write(' ')
        ..write(key)
        ..write('=')
        ..write(clean);
    });
    _lines.add(buffer.toString());
    if (_lines.length > _maxLines) {
      _lines.removeRange(0, _lines.length - _maxLines);
    }
  }

  /// نص الأثر كله، الأحدث في الآخر.
  String text() => _lines.join('\n');

  /// أثر آخر محاولة لمنطقة واحدة بس.
  String currentText(String area) {
    final id = _current[area];
    if (id == null) return '';
    return _lines
        .where((line) => line.contains('trace=$id '))
        .join('\n');
  }

  void clear() {
    _lines.clear();
    _current.clear();
  }
}

/// الأرقام المشتقة من أثر تشغيل واحد.
///
/// الأسماء بتقول اللي بيتقاس بالظبط:
/// - [tapToWidgetVisibleMs]: من الدوسة لحد ما المشغّل اترسم على الشاشة.
/// - [tapToFirstPositionTickMs]: من الدوسة لحد أول تكّة في موضع التشغيل.
///   دي **مش** زمن الإطار الأول: الموضع بيتحرك حتى لو الصورة لسه ماظهرتش.
/// - [tapToFirstFrameRenderedMs]: فاضي دايمًا حاليًا، لأن `video_player`
///   مابيوصلش `onRenderedFirstFrame` من ExoPlayer. لو اتضاف يوم ما، السطر
///   ده هو اللي هيتحسب منه.
class PlayTraceMetrics {
  const PlayTraceMetrics({
    this.tapToWidgetVisibleMs,
    this.tapToFirstPositionTickMs,
    this.tapToFirstFrameRenderedMs,
  });

  final int? tapToWidgetVisibleMs;
  final int? tapToFirstPositionTickMs;
  final int? tapToFirstFrameRenderedMs;

  bool get isEmpty =>
      tapToWidgetVisibleMs == null &&
      tapToFirstPositionTickMs == null &&
      tapToFirstFrameRenderedMs == null;

  String get line {
    String value(int? ms) => ms == null ? '-' : '$ms';
    return 'tap_to_player_widget_visible_ms=${value(tapToWidgetVisibleMs)} '
        'tap_to_first_position_tick_ms=${value(tapToFirstPositionTickMs)} '
        'tap_to_first_frame_rendered_ms=${value(tapToFirstFrameRenderedMs)}';
  }
}

/// بيحسب الأرقام المشتقة من نص الأثر. بيرجّع فاضي لو مفيش PLAY_TAP.
PlayTraceMetrics derivePlayMetrics(String traceText) {
  int? tap;
  int? widget;
  int? tick;
  int? frame;
  final pattern = RegExp(r'event=(\S+) elapsed_ms=(\d+)');
  for (final line in traceText.split('\n')) {
    if (!line.startsWith('SAFI_PLAY')) continue;
    final match = pattern.firstMatch(line);
    if (match == null) continue;
    final event = match.group(1);
    final ms = int.tryParse(match.group(2) ?? '');
    if (ms == null) continue;
    switch (event) {
      case 'PLAY_TAP':
        tap ??= ms;
      case 'PLAYER_WIDGET_VISIBLE':
        widget ??= ms;
      case 'FIRST_POSITION_TICK':
        tick ??= ms;
      case 'FIRST_FRAME_RENDERED':
        frame ??= ms;
    }
  }
  if (tap == null) return const PlayTraceMetrics();
  int? delta(int? to) => to == null ? null : (to - tap!).clamp(0, 1 << 30);
  return PlayTraceMetrics(
    tapToWidgetVisibleMs: delta(widget),
    tapToFirstPositionTickMs: delta(tick),
    tapToFirstFrameRenderedMs: delta(frame),
  );
}
