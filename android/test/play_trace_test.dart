import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/play_trace.dart';

/// صيغة الأثر: `SAFI_PLAY trace=<id> event=<EVENT> elapsed_ms=<n> thread=<name> key=value`
void main() {
  setUp(() => PlayTrace.instance.clear());

  test('السطر بالصيغة المطلوبة بالظبط', () {
    final trace = PlayTrace.instance;
    final id = trace.begin(videoHash: 'abc123', source: 'youtube');
    trace.log('RESOLVE_END', fields: <String, String>{'success': '1', 'format': '22'});
    final lines = trace.text().split('\n');
    final pattern = RegExp(
      r'^SAFI_PLAY trace=\S+ event=[A-Z_]+ elapsed_ms=\d+ thread=\S+( \S+=\S+)*$',
    );
    for (final line in lines) {
      expect(pattern.hasMatch(line), isTrue, reason: line);
    }
    expect(lines.first, contains('event=PLAY_TAP'));
    expect(lines.first, contains('trace=$id'));
    expect(lines.last, contains('format=22'));
  });

  test('القيم اللي فيها مسافات أو = بتتنضف عشان السطر يفضل واحد', () {
    final trace = PlayTrace.instance;
    trace.begin();
    trace.log('PLAY_ERROR', fields: <String, String>{'reason': 'a b=c'});
    expect(trace.text(), contains('reason=a_b_c'));
    expect(trace.text().split('\n').length, 2);
  });

  test('currentText بيرجّع أثر المحاولة الأخيرة بس', () {
    final trace = PlayTrace.instance;
    trace.begin(videoHash: 'one');
    trace.log('PLAYER_READY');
    trace.begin(videoHash: 'two');
    trace.log('PLAYER_READY');
    final current = trace.currentText().split('\n');
    expect(current.length, 2);
    expect(current.every((line) => line.contains('two') || line.contains('PLAYER_READY')), isTrue);
    expect(trace.currentText(), isNot(contains('one')));
  });

  test('الأرقام المشتقة: أسماء بتقول اللي بيتقاس، والإطار الأول مش مدّعى', () {
    const text = 'SAFI_PLAY trace=p1 event=PLAY_TAP elapsed_ms=10 thread=dart\n'
        'SAFI_PLAY trace=p1 event=PLAYER_WIDGET_VISIBLE elapsed_ms=310 thread=dart\n'
        'SAFI_PLAY trace=p1 event=FIRST_POSITION_TICK elapsed_ms=910 thread=dart';
    final metrics = derivePlayMetrics(text);
    expect(metrics.tapToWidgetVisibleMs, 300);
    expect(metrics.tapToFirstPositionTickMs, 900);
    expect(metrics.tapToFirstFrameRenderedMs, isNull,
        reason: 'مفيش قياس إطار أول حقيقي، فماينفعش يطلع رقم');
    expect(metrics.line, contains('tap_to_first_position_tick_ms=900'));
    expect(metrics.line, contains('tap_to_first_frame_rendered_ms=-'));
  });

  test('بصمة الفيديو قصيرة ومش الرابط', () {
    final hash = PlayTrace.hashVideo('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
    expect(hash.length, 8);
    expect(hash.contains('youtube'), isFalse);
    expect(PlayTrace.hashVideo(null), '-');
  });
}
