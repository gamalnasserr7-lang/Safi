import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/watch_prepare.dart';

/// بوابة التجهيز: مهمة واحدة لكل فيديو+جودة، وسقف محاولات.
void main() {
  test('نفس المفتاح بيرجّع نفس المهمة بدل ما يبدأ واحدة تانية', () async {
    final gate = WatchJobGate();
    final first = Completer<String>();
    gate.recordStart('v|18|360p');
    gate.track('v|18|360p', first.future);

    expect(gate.inFlight('v|18|360p'), isNotNull);
    expect(gate.inFlight('v|137|1080p'), isNull);
    expect(gate.attempts('v|18|360p'), 1);
    first.complete('path');
    await first.future;
  });

  test('المهمة بتتفك أول ما تخلص، والسقف بيمنع التالتة', () async {
    final gate = WatchJobGate(maxAttempts: 2);
    for (var i = 0; i < 2; i++) {
      expect(gate.canStart('v'), isTrue, reason: 'محاولة ${i + 1}');
      gate.recordStart('v');
      final c = Completer<String>();
      gate.track('v', c.future);
      c.complete('p');
      await c.future;
      await Future<void>.delayed(Duration.zero);
      expect(gate.inFlight('v'), isNull, reason: 'اتفكّت بعد الخلاص');
    }
    expect(gate.canStart('v'), isFalse, reason: 'محاولتين وبس');
    expect(gate.attempts('v'), 2);
  });

  test('مفتاح مختلف ليه عدّاد لوحده', () {
    final gate = WatchJobGate(maxAttempts: 1);
    gate.recordStart('a');
    expect(gate.canStart('a'), isFalse);
    expect(gate.canStart('b'), isTrue);
  });
}
