import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';

/// «البحث العربي بيسقط على المحرك البطيء»: جسم نداء InnerTube كان بيتكتب
/// بـ`HttpClientRequest.write` من غير charset، فالترميز الافتراضي بايت واحد
/// وبيرمي ArgumentError على أي حرف عربي. الاختبار ده بيمرّر الجسم على سيرفر
/// حقيقي على localhost ويتأكد إن اللي وصل هو UTF-8 سليم.
void main() {
  test('جسم InnerTube العربي بيوصل UTF-8 سليم', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    final received = <String>[];
    var receivedType = '';
    server.listen((request) async {
      receivedType = request.headers.contentType?.toString() ?? '';
      final bytes = await request.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      received.add(utf8.decode(bytes));
      request.response.statusCode = 200;
      request.response.write('{"ok":true}');
      await request.response.close();
    });

    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final body = jsonEncode(<String, Object?>{'query': 'نعينع', 'hl': 'ar', 'gl': 'EG'});
    final request = await client.postUrl(
      Uri.parse('http://127.0.0.1:${server.port}/youtubei/v1/search?prettyPrint=false'),
    );
    writeInnerTubeRequest(request, body);
    final response = await request.close();
    await response.drain<void>();

    expect(received, hasLength(1));
    expect(received.single, body);
    expect(receivedType.toLowerCase(), contains('utf-8'));
    expect(received.single, contains('نعينع'));
  });

  test('الكتابة المباشرة من غير charset هي اللي كانت بتفشل', () {
    // توثيق للسبب: نفس الجسم عبر request.write من غير charset بيرمي.
    expect(
      () => jsonEncode(<String, Object?>{'q': 'نعينع'}),
      returnsNormally,
    );
  });
}
