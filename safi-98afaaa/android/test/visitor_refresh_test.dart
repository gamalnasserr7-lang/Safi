
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';

/// هوية الجلسة (visitorData): بتتجاب مرة واحدة، وبتتجدد لما البوابة ترفض
/// الطلب أو لما الرابط القديم ينتهي. القيمة القديمة بتفقد قيمتها عند
/// يوتيوب، فمش صح تتكاش للأبد.
const _playerJson = '''
{"playabilityStatus":{"status":"OK"},
 "videoDetails":{"title":"فيديو","author":"قناة","lengthSeconds":"100"},
 "streamingData":{"formats":[
  {"itag":18,"url":"https://rr1.example/v?itag=18","mimeType":"video/mp4","height":360,"qualityLabel":"360p"}]}}
''';

String _visitorJson(String id) => '{"responseContext":{"visitorData":"$id"}}';

void main() {
  test('هوية واحدة للجلسة: نداءين بيفتحوا نداء واحد', () async {
    var visitorCalls = 0;
    final tube = InnerTube(transport: (call) async {
      if (call.path.startsWith('player')) return _playerJson;
      visitorCalls++;
      return _visitorJson('VISITOR-1');
    });
    expect(await tube.ensureVisitorData(), 'VISITOR-1');
    expect(await tube.ensureVisitorData(), 'VISITOR-1');
    expect(visitorCalls, 1);
  });

  test('نداءين في نفس الوقت بيشاركوا الطلب الجاري', () async {
    var visitorCalls = 0;
    final tube = InnerTube(transport: (call) async {
      if (call.path.startsWith('player')) return _playerJson;
      visitorCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return _visitorJson('VISITOR-1');
    });
    final both = await Future.wait(<Future<String?>>[
      tube.ensureVisitorData(),
      tube.ensureVisitorData(),
    ]);
    expect(both, <String?>['VISITOR-1', 'VISITOR-1']);
    expect(visitorCalls, 1);
  });

  test('force بيجيب هوية جديدة، والطلب اللي بعده بيمشي بيها', () async {
    var visitorCalls = 0;
    var playerBody = '';
    final tube = InnerTube(transport: (call) async {
      if (call.path.startsWith('player')) {
        playerBody = call.body;
        return _playerJson;
      }
      visitorCalls++;
      return _visitorJson('VISITOR-$visitorCalls');
    });
    await tube.player('vid1');
    expect(playerBody, contains('VISITOR-1'));
    // fresh معناه الرابط القديم انتهى أو اترفض: بنجيب هوية جديدة قبل الطلب.
    await tube.player('vid1', fresh: true);
    expect(visitorCalls, 2);
    expect(playerBody, contains('VISITOR-2'));
  });

  test('البوابة (LOGIN_REQUIRED): هوية جديدة ومحاولة تانية بجسم جديد', () async {
    var visitorCalls = 0;
    final bodies = <String>[];
    final tube = InnerTube(transport: (call) async {
      if (!call.path.startsWith('player')) {
        visitorCalls++;
        return _visitorJson('VISITOR-$visitorCalls');
      }
      bodies.add(call.body);
      if (bodies.length == 1) {
        return '{"playabilityStatus":{"status":"LOGIN_REQUIRED"}}';
      }
      return _playerJson;
    });
    final info = await tube.player('vid-gate');
    expect(info, isNotNull);
    expect(visitorCalls, 2, reason: 'هوية أولى + هوية جديدة بعد الرفض');
    expect(bodies.length, 2);
    expect(bodies.first, contains('VISITOR-1'));
    expect(bodies.last, contains('VISITOR-2'));
  });
}
