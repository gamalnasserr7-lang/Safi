import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/innertube.dart';

/// InnerTube: بحث وهوية وترجمات من رد يوتيوب نفسه، وكل فشل بيرجّع null
/// عشان المحرك يكمّل.
const _searchJson = '''
{"contents":{"twoColumnSearchResultsRenderer":{"primaryContents":{"sectionListRenderer":{"contents":[
{"itemSectionRenderer":{"contents":[
{"videoRenderer":{"videoId":"OZeoWbXD9cw","title":{"runs":[{"text":"قهوة فايق"}]},
 "lengthText":{"simpleText":"1:02:05"},"viewCountText":{"simpleText":"1,234,567 مشاهدة"},
 "ownerText":{"runs":[{"text":"قناة"}]},
 "thumbnail":{"thumbnails":[{"url":"https://i.ytimg.com/vi/OZeoWbXD9cw/hq.jpg"}]}}}
]}}]}}}},
"continuationCommand":{"token":"TOKEN-2"}}
''';

const _playerJson = '''
{"videoDetails":{"title":"A1 English Listening Practice","author":"Listening Time","lengthSeconds":"223",
 "thumbnail":{"thumbnails":[{"url":"https://i.ytimg.com/vi/erjMgola4fQ/hq.jpg"}]}},
 "captions":{"playerCaptionsTracklistRenderer":{"captionTracks":[
  {"languageCode":"en","kind":"asr","name":{"simpleText":"English (auto)"},"baseUrl":"https://www.youtube.com/api/timedtext?v=erjMgola4fQ&lang=en"},
  {"languageCode":"en","kind":"","name":{"simpleText":"English"},"baseUrl":"https://www.youtube.com/api/timedtext?v=erjMgola4fQ&lang=en2"}
 ]}}}
''';


/// الشكل الجديد للبحث: lockupViewModel بدل videoRenderer، وفيه شورت لازم يتخطى.
const _lockupJson = '''
{"contents":{"lockupViewModel":{"contentId":"AAA111bbb22","contentType":"LOCKUP_CONTENT_TYPE_VIDEO",
 "metadata":{"lockupMetadataViewModel":{"title":{"content":"فيديو بالشكل الجديد"},
  "metadata":{"contentMetadataViewModel":{"metadataRows":[
   {"metadataParts":[{"text":{"content":"قناة تانية"}},{"text":{"content":"12 ألف مشاهدة"}}]}]}}}},
 "thumbnailViewModel":{"thumbnailViewModel":{"image":{"sources":[{"url":"https://i.ytimg.com/vi/AAA111bbb22/hq.jpg"}]},
  "overlays":[{"thumbnailOverlayBadgeViewModel":{"thumbnailBadges":[
   {"thumbnailBadgeViewModel":{"text":"8:15"}}]}}]}}},
 "shortsLockupViewModel":{"entityId":"shorts-shelf","onTap":{"reelWatchEndpoint":{"videoId":"SHORT123456"}}}}}
''';

void _newTests() {
  test('الشكل الجديد للبحث بيتقرا، والشورتس بتتخطى', () async {
    final tube = InnerTube(transport: (call) async => _lockupJson);
    final found = await tube.search('قهوة');
    expect(found, isNotNull);
    expect(found!.results.length, 1);
    expect(found.results.single.id, 'AAA111bbb22');
    expect(found.results.single.title, 'فيديو بالشكل الجديد');
    expect(found.results.single.uploader, 'قناة تانية');
    expect(found.results.single.viewCount, 12000);
    expect(found.results.single.durationSeconds, 495);
    expect(found.results.any((result) => result.id == 'SHORT123456'), isFalse);
  });

  test('البحث بيطلب فيديوهات بس وبياخد visitorData من الرد', () async {
    var searchBody = '';
    var playerBody = '';
    final tube = InnerTube(transport: (call) async {
      if (call.path == 'search') {
        searchBody = call.body;
        return '''{"responseContext":{"visitorData":"VISITOR-1"},"contents":{"videoRenderer":
          {"videoId":"OZeoWbXD9cw","title":{"runs":[{"text":"x"}]}}}}''';
      }
      playerBody = call.body;
      return _playerJson;
    });
    await tube.search('قهوة');
    expect(searchBody, contains('EgIQAQ'));
    expect(tube.visitorData, 'VISITOR-1');
    await tube.player('erjMgola4fQ');
    expect(playerBody, contains('VISITOR-1'));
  });

  test('الفحص بيبدأ بـIOS وبعده ANDROID وبعده ANDROID_VR', () async {
    final clients = <String>[];
    final tube = InnerTube(transport: (call) async {
      // نداء visitor_id مش جزء من الترتيب: بنسجل نداءات الفحص بس.
      if (call.path.startsWith('player')) clients.add(call.client);
      if (call.path.startsWith('player') &&
          (call.client == 'IOS' || call.client == 'ANDROID')) {
        return '''{"playabilityStatus":{"status":"LOGIN_REQUIRED"}}''';
      }
      return _playerJson;
    });
    final info = await tube.player('erjMgola4fQ');
    expect(info, isNotNull);
    expect(info!.client, 'ANDROID_VR');
    // ترتيب عملاء الفحص: IOS الأول، وبعده ANDROID، وبعده ANDROID_VR.
    // مفيش نداء WEB_SAFARI زيادة: البحث عن مانيفست HLS اتشال (كان بيكلّف
    // ١٩٠-٨٤٠ ملّي في كل فتح وبيرجع فاضي)، والمسار المباشر بقى DASH من
    // نفس الرد.
    expect(clients, <String>['IOS', 'ANDROID', 'ANDROID_VR']);
  });

  test('الترتيب كامل: IOS, ANDROID, ANDROID_VR, وبعدهم IOS تاني', () async {
    final clients = <String>[];
    final tube = InnerTube(transport: (call) async {
      if (!call.path.startsWith('player')) return '{"responseContext":{}}';
      clients.add(call.client);
      // أول تلاتة بيتقفلوا بالبوابة، والرابع (IOS تاني) بيرد ببيانات.
      if (clients.length < 4) {
        return '{"playabilityStatus":{"status":"LOGIN_REQUIRED"}}';
      }
      return _progressiveJson;
    });
    final info = await tube.player('vid-chain');
    expect(info, isNotNull);
    expect(clients, <String>['IOS', 'ANDROID', 'ANDROID_VR', 'IOS']);
  });

  test('التعليقات بتعلّم اللغة القابلة للترجمة', () {
    const raw = '''{"videoDetails":{"title":"t","lengthSeconds":"10"},
      "captions":{"playerCaptionsTracklistRenderer":{"captionTracks":[
      {"languageCode":"en","baseUrl":"https://x/1","isTranslatable":true,
       "name":{"simpleText":"English"}}]}}}''';
    final info = InnerTube.parsePlayer(raw);
    expect(info, isNotNull);
    expect(info!.subtitles.single.translatable, isTrue);
  });
}

/// رد android على فيديو مالوش ملف واحد بصوت وصورة: adaptive بس (فيديو من
/// غير صوت + صوت لوحده). ده اللي بيوصل على شبكة المستخدم.
const _videoOnlyJson = '''
{"videoDetails":{"title":"فيديو بصوت","author":"قناة","lengthSeconds":"100"},
 "streamingData":{"adaptiveFormats":[
  {"itag":137,"url":"https://rr1---sn-x.googlevideo.com/videoplayback?itag=137","mimeType":"video/mp4","height":1080,"contentLength":"5000000"},
  {"itag":136,"url":"https://rr1---sn-x.googlevideo.com/videoplayback?itag=136","mimeType":"video/mp4","height":720,"contentLength":"3000000"},
  {"itag":140,"url":"https://rr1---sn-x.googlevideo.com/videoplayback?itag=140","mimeType":"audio/mp4","contentLength":"900000"}
 ]}}
''';

/// رد سفاري: مانيفست HLS فيه صورة وصوت مدمجين.
const _hlsJson = '''
{"videoDetails":{"title":"فيديو بصوت","author":"قناة","lengthSeconds":"100"},
 "streamingData":{"hlsManifestUrl":"https://manifest.googlevideo.com/api/manifest/hls_playlist/expire/1/id/vid123/index.m3u8"}}
''';

/// رد سفاري من غير مانيفست (فيديو مش متاح على المسار ده).
const _hlsAbsentJson = '''
{"videoDetails":{"title":"فيديو بصوت","author":"قناة","lengthSeconds":"100"},
 "streamingData":{"adaptiveFormats":[]}}
''';

/// رد فيه ملف واحد بصوت وصورة: مفيش أي داعي لسفاري.
const _progressiveJson = '''
{"videoDetails":{"title":"فيديو بصوت","author":"قناة","lengthSeconds":"100"},
 "streamingData":{"formats":[
  {"itag":18,"url":"https://rr1---sn-x.googlevideo.com/videoplayback?itag=18","mimeType":"video/mp4","height":360,"qualityLabel":"360p","contentLength":"2000000"}
 ]}}
''';

/// مسار HLS: مش بيتسأل غير لما رد android يبقى من غير صوت، وكل فشل فيه
/// بيسيب نتيجة android زي ما هي. الأربع حالات اللي لازم تتغطى: موجود،
/// ناقص، خطأ، مهلة.
void _hlsRouteTests() {
  /// بيجمع العملاء اللي اتبعتلهم طلب /player (بعد شيل WEB بتاع visitorData).
  List<String> playerClients(List<String> calls) =>
      calls.where((client) => client != 'WEB').toList();

  test('مفيش صوت من android: مفيش نداء سفاري، والصفوف بتفضل للشيت', () async {
    final calls = <String>[];
    final tube = InnerTube(transport: (call) async {
      calls.add(call.client);
      if (!call.path.startsWith('player')) throw Exception('visitor');
      if (call.client == 'ANDROID') return _videoOnlyJson;
      if (call.client == 'WEB_SAFARI') return _hlsJson;
      throw Exception('unexpected ${call.client}');
    });
    final info = await tube.player('vid123');
    expect(info, isNotNull);
    expect(info!.title, 'فيديو بصوت');
    // مفيش مانيفست HLS: النداء الزيادة اتشال، والتشغيل المباشر بيتم بالـDASH.
    expect(info.streamKind, isNot('hls'));
    // صفوف الجودات السريعة بتوصل للشيت زي ما هي.
    expect(info.fastFormats, isNotEmpty);
    expect(playerClients(calls), <String>['IOS', 'ANDROID']);
  });

  test('سفاري من غير مانيفست: مفيش ستريم، والصفوف بتفضل للشيت', () async {
    final tube = InnerTube(transport: (call) async {
      if (!call.path.startsWith('player')) throw Exception('visitor');
      if (call.client == 'ANDROID') return _videoOnlyJson;
      if (call.client == 'WEB_SAFARI') return _hlsAbsentJson;
      throw Exception('unexpected ${call.client}');
    });
    final info = await tube.player('vid123');
    expect(info, isNotNull);
    expect(info!.title, 'فيديو بصوت');
    // العقد: مفيش ملف واحد بصوت وصورة ومفيش مانيفست => مفيش ستريم يتسلّم
    // للمشغّل. اللي كان بيحصل قبل كده إن رابط فيديو-بس بيوصل للمشغّل ويعلّق.
    expect(info.streamUrl, isNull);
    expect(info.streamKind, '-');
    expect(info.streamClient, isEmpty);
    // الصفوف نفسها بتفضل: الشيت بيعرضها، والتنزيل بيمشي من المحرك.
    expect(info.fastFormats, isNotEmpty);
    expect(
      info.fastFormats.where((row) => row.id.startsWith('fast-v-')),
      isNotEmpty,
    );
  });

  test('سفاري بيرمي خطأ: مفيش ستريم كمان، والصفوف بتفضل', () async {
    final tube = InnerTube(transport: (call) async {
      if (!call.path.startsWith('player')) throw Exception('visitor');
      if (call.client == 'ANDROID') return _videoOnlyJson;
      if (call.client == 'WEB_SAFARI') throw Exception('boom');
      throw Exception('unexpected ${call.client}');
    });
    final info = await tube.player('vid123');
    expect(info, isNotNull);
    expect(info!.streamUrl, isNull);
    expect(info.streamKind, '-');
    expect(info.fastFormats, isNotEmpty);
  });

  test('سفاري بيعلّق: المهلة بتقفل الطلب، ومفيش ستريم كمان', () async {
    final tube = InnerTube(
      timeout: const Duration(milliseconds: 50),
      transport: (call) {
        if (!call.path.startsWith('player')) return Future<String>.error(Exception('visitor'));
        if (call.client == 'ANDROID') return Future<String>.value(_videoOnlyJson);
        return Completer<String>().future;
      },
    );
    final info = await tube.player('vid123');
    expect(info, isNotNull);
    // المهلة قفلت طلب سفاري، وبما إن مفيش مانيفست ومفيش ملف واحد: مفيش
    // ستريم. نفس عقد الحالتين اللي فوق.
    expect(info!.streamUrl, isNull);
    expect(info.streamKind, '-');
    expect(info.fastFormats, isNotEmpty);
  });

  test('شبكة بطيئة: عميل رد بعد ٣ ثواني بيتقبل (المهلة ١٠ ثواني)', () async {
    // في تقرير الجهاز نفس الطلب عمل timeout عند ٥ ثواني، وبعدها رد في
    // ١.٦ ثانية. المهلة القديمة كانت بتحوّل ده لفشل كامل.
    final tube = InnerTube(transport: (call) async {
      if (!call.path.startsWith('player')) throw Exception('visitor');
      if (call.client == 'ANDROID') {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        return _progressiveJson;
      }
      throw Exception('unexpected ${call.client}');
    }, timeout: const Duration(milliseconds: 150));
    final info = await tube.player('vid123');
    expect(info, isNotNull);
    expect(info!.streamKind, 'progressive');
  });

  test('سقف المرحلة: مابيستناش عميلين كاملين ورا بعض', () async {
    // عميلين بمهلة ٨٠ms وسقف ١٠٠ms: التاني بياخد الباقي بس، والمرحلة
    // كلها بتقف عند السقف.
    final tube = InnerTube(
      transport: (call) => Completer<String>().future,
      timeout: const Duration(milliseconds: 80),
      playerBudget: const Duration(milliseconds: 100),
    );
    final started = DateTime.now();
    final info = await tube.player('vid123');
    final elapsed = DateTime.now().difference(started);
    expect(info, isNull);
    expect(elapsed.inMilliseconds, lessThan(400));
  });

  test('فيه ملف واحد بصوت وصورة: سفاري مش بيتسأل خالص', () async {
    final calls = <String>[];
    final tube = InnerTube(transport: (call) async {
      calls.add(call.client);
      if (!call.path.startsWith('player')) throw Exception('visitor');
      if (call.client == 'ANDROID') return _progressiveJson;
      throw Exception('unexpected ${call.client}');
    });
    final info = await tube.player('vid123');
    expect(info, isNotNull);
    expect(info!.streamKind, 'progressive');
    expect(info.streamClient, 'ANDROID');
    expect(info.streamUrl, contains('itag=18'));
    expect(playerClients(calls), <String>['IOS', 'ANDROID']);
  });
}

void main() {
  _vrShapeTests();
  _hlsRouteTests();
  _newTests();
  test('البحث بيتقرا: صفوف وثاني صفحة', () async {
    final tube = InnerTube(transport: (call) async {
      expect(call.path, 'search');
      expect(call.body, contains('قهوة'));
      return _searchJson;
    });
    final found = await tube.search('قهوة');
    expect(found, isNotNull);
    expect(found!.results.single.id, 'OZeoWbXD9cw');
    expect(found.results.single.title, 'قهوة فايق');
    expect(found.results.single.durationSeconds, 3725);
    expect(found.results.single.viewCount, 1234567);
    expect(found.continuation, 'TOKEN-2');
  });

  test('الـplayer بيرجّع الهوية وقايمة الترجمات، والمرفوعة بتغلب التلقائي', () async {
    final tube = InnerTube(transport: (call) async => _playerJson);
    final info = await tube.player('erjMgola4fQ');
    expect(info, isNotNull);
    expect(info!.title, 'A1 English Listening Practice');
    expect(info.durationSeconds, 223);
    // نفس اللغة مرتين: واحد بس بيفضل.
    expect(info.subtitles.length, 1);
    expect(info.subtitles.single.code, 'en');
  });

  test('فشل الشبكة بيرجّع null بدل ما يرمي', () async {
    final tube = InnerTube(transport: (call) async => throw Exception('down'));
    expect(await tube.search('x'), isNull);
    expect(await tube.player('x'), isNull);
  });

  test('رد مش مفهوم بيرجّع null', () async {
    final tube = InnerTube(transport: (call) async => '<html>');
    expect(await tube.search('x'), isNull);
    expect(await tube.player('x'), isNull);
  });

  test('مهلة: بيرجّع null بدل ما يعلّق', () async {
    final tube = InnerTube(
      transport: (call) => Completer<String>().future,
      timeout: const Duration(milliseconds: 50),
    );
    expect(await tube.search('x'), isNull);
  });

  test('النتيجة بتتكاش، والنداء التاني مش بيطلع', () async {
    var calls = 0;
    final tube = InnerTube(transport: (call) async {
      calls++;
      return _searchJson;
    });
    await tube.search('قهوة');
    await tube.search('قهوة');
    expect(calls, 1);
  });
}

/// رد android_vr: playabilityStatus وstreamingData من غير videoDetails.
/// قبل كده كنا بنرفض الرد كله ونسيب المحرك، مع إن الرابط ده مش محتاج توكن.
void _vrShapeTests() {
  group('شكل رد android_vr', () {
    test('من غير videoDetails: الرابط المبكّر بيتقبل', () {
      const body = '{"playabilityStatus":{"status":"OK"},'
          '"streamingData":{"formats":[{"url":"https://rr1.example/v?sig=x",'
          '"mimeType":"video/mp4","height":360,"qualityLabel":"360p"}]}}';
      final player = InnerTube.parsePlayer(body);
      expect(player, isNotNull);
      expect(player!.streamUrl, 'https://rr1.example/v?sig=x');
      expect(player.title, '', reason: 'العنوان بييجي من المحرك أو من الكارت');
    });

    test('جسم مفيهوش لا تفاصيل ولا ستريم ولا ترجمة: مرفوض', () {
      expect(InnerTube.parsePlayer('{"playabilityStatus":{"status":"ERROR"}}'), isNull);
      expect(InnerTube.parsePlayer('not json'), isNull);
    });

    // الفرق اللي المستخدم حسّه: رد سليم من غير قايمة ترجمات مش معناه
    // «مفيش ترجمة». الإجابة النهائية بتيجي بس من قايمة حقيقية.
    test('قايمة الترجمات: مفتاح captionTracks هو اللي بيقول إنها اتفحصت', () {
      const noCaptionsKey = '{"videoDetails":{"title":"فيديو","lengthSeconds":"60"},'
          '"streamingData":{"formats":[{"url":"https://x/v.mp4","mimeType":"video/mp4"}]}}';
      final unknown = InnerTube.parsePlayer(noCaptionsKey);
      expect(unknown, isNotNull);
      expect(unknown!.captionsKnown, isFalse);
      expect(unknown.subtitles, isEmpty);

      const emptyList = '{"videoDetails":{"title":"فيديو","lengthSeconds":"60"},'
          '"captions":{"playerCaptionsTracklistRenderer":{"captionTracks":[]}},'
          '"streamingData":{"formats":[{"url":"https://x/v.mp4","mimeType":"video/mp4"}]}}';
      final none = InnerTube.parsePlayer(emptyList);
      expect(none, isNotNull);
      expect(none!.captionsKnown, isTrue);
      expect(none.subtitles, isEmpty);

      const oneTrack = '{"videoDetails":{"title":"فيديو","lengthSeconds":"60"},'
          '"captions":{"playerCaptionsTracklistRenderer":{"captionTracks":['
          '{"languageCode":"ar","name":{"simpleText":"العربية"}}]}},'
          '"streamingData":{"formats":[{"url":"https://x/v.mp4","mimeType":"video/mp4"}]}}';
      final withTrack = InnerTube.parsePlayer(oneTrack);
      expect(withTrack, isNotNull);
      expect(withTrack!.captionsKnown, isTrue);
      expect(withTrack.subtitles.map((t) => t.code), contains('ar'));

      // الغياب من عميل معروف إنه بيرجّع ترجمات = إجابة نهائية؛ ومن عميل
      // تاني = «مش معروف»، عشان ما نقولش «مفيش ترجمة» على فيديو ليه ترجمة.
      expect(captionBearingClient('ANDROID'), isTrue);
      expect(captionBearingClient('IOS'), isTrue);
      expect(captionBearingClient('ANDROID_VR'), isFalse);
      expect(captionBearingClient(''), isFalse);

      // تركة من غير رابط: تفضل في القايمة للتنزيل، بس مش قابلة للعرض.
      const noUrl = '{"videoDetails":{"title":"فيديو","lengthSeconds":"60"},'
          '"captions":{"playerCaptionsTracklistRenderer":{"captionTracks":['
          '{"languageCode":"ar","name":{"simpleText":"العربية"}}]}}}';
      final trackNoUrl = InnerTube.parsePlayer(noUrl);
      expect(trackNoUrl, isNotNull);
      expect(trackNoUrl!.captionsKnown, isTrue);
      expect(trackNoUrl.subtitles.single.playable, isFalse);
    });

    test('تشخيص الجسم: الطول والمفاتيح والاستعلام بيتشال', () {
      const body = '{"playabilityStatus":{"status":"ERROR"},"x":"https://a.example/p?token=secret"}';
      final text = describePlayerBody(body);
      expect(text, contains('bytes='));
      expect(text, contains('playabilityStatus'));
      expect(text, isNot(contains('token=secret')));
    });
  });
}
