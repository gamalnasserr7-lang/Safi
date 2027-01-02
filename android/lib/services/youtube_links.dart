/// قراءة لينك يوتيوب وتحويله للشكل اللي المحرك بيفهمه.
///
/// المحرك عنده أمر واحد لسرد القنوات وقوايم التشغيل (`playlist`)، فكل الشغل
/// هنا: ناخد اللي المستخدم لزقه ونحوّله للينك الصح، أو نقول له بالعربي ليه
/// اللينك ده مش هينفع.
///
/// الدوال هنا نقية (مفيش شبكة ولا حالة) عشان تتختبر لوحدها.
library;

/// نتيجة قراءة لينك.
class YoutubeTarget {
  const YoutubeTarget._({this.url, this.problem, this.singleVideo = false});

  /// اللينك الجاهز لسرد الفيديوهات، أو null لو مفيش.
  final String? url;

  /// رسالة عربية توضّح المشكلة، بتظهر للمستخدم زي ما هي.
  final String? problem;

  /// اللينك ده فيديو واحد مش قناة ولا قائمة.
  final bool singleVideo;

  bool get ok => url != null && problem == null;

  /// قناة (مش قائمة تشغيل): بنعرض عدد العناصر على إنه «اللي جبناه».
  bool get isChannel => ok && url!.contains('/videos');

  const YoutubeTarget.channel(String url) : this._(url: url);
}

/// أقصى عدد بنجيبه في المرة الواحدة. يوتيوب بيدي ~١٠٠ عنصر في الصفحة،
/// و٥٠ رقم بيخلي أول نتيجة تبان في ثانية أو اتنين على الموبايل.
const int youtubePageSize = 50;

/// بيحوّل لينك قناة أو قائمة تشغيل لشكل جاهز للسرد.
///
/// القواعد:
/// * قائمة تشغيل (`list=`) بتفضل زي ما هي.
/// * قناة بصيغة `/channel/UC...` بتتحول لقائمة الرفع بتاعتها (`UU...`)،
///   لأن تاب القناة ساعات بينسى فيديوهات غير متاحة، وقائمة الرفع بتجيبهم.
/// * `@handle` أو `/c/` أو `/user/` بنضيف عليها `/videos`.
/// * لينك فيديو واحد مش بيعدّي: مكانه تاب التنزيل.
YoutubeTarget parseYoutubeTarget(String raw) {
  var text = raw.trim();
  if (text.isEmpty) {
    return const YoutubeTarget._(problem: 'الصق لينك قناة أو قائمة تشغيل.');
  }
  // المستخدم ساعات بيلزق الكلام مع اللينك، فبناخد أول حاجة شكلها لينك.
  final tokens = text.split(RegExp(r'\s+')).where((part) => part.isNotEmpty).toList();
  final linkToken = tokens.firstWhere(
    (part) {
      final lower = part.toLowerCase();
      return lower.contains('://') ||
          lower.startsWith('youtube.com') ||
          lower.startsWith('www.youtube.com') ||
          lower.startsWith('m.youtube.com') ||
          lower.startsWith('youtu.be');
    },
    orElse: () => tokens.isEmpty ? '' : tokens.first,
  );
  if (linkToken.isNotEmpty) text = linkToken;

  if (!text.contains('://')) {
    final lower = text.toLowerCase();
    if (lower.startsWith('youtube.com') ||
        lower.startsWith('www.youtube.com') ||
        lower.startsWith('m.youtube.com') ||
        lower.startsWith('youtu.be')) {
      text = 'https://$text';
    }
  }

  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) {
    return const YoutubeTarget._(problem: 'اللينك مش مفهوم. الصق لينك قناة أو قائمة تشغيل من يوتيوب.');
  }
  final host = uri.host.toLowerCase().replaceFirst('www.', '').replaceFirst('m.', '');
  if (host != 'youtube.com' && host != 'youtu.be' && host != 'music.youtube.com') {
    return const YoutubeTarget._(
      problem: 'اللينك ده مش من يوتيوب. الصق لينك قناة أو قائمة تشغيل.',
    );
  }

  final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
  final isShortLink = host == 'youtu.be';

  // قائمة تشغيل: بتفضل زي ما هي، ومعاها بنشيل أي باراميتر زيادة.
  final listId = uri.queryParameters['list'];
  if (listId != null && listId.trim().isNotEmpty) {
    return YoutubeTarget.channel('https://www.youtube.com/playlist?list=${listId.trim()}');
  }

  // فيديو واحد: بنقول للمستخدم يوديه فين بدل ما نرجّع قائمة فاضية.
  if (isShortLink || segments.contains('watch') || segments.contains('shorts') || segments.contains('live')) {
    if (segments.contains('shorts') && segments.length >= 2) {
      return const YoutubeTarget._(
        singleVideo: true,
        problem: 'ده لينك فيديو واحد. سيبه في تاب التنزيل، أو الصق لينك قناة أو قائمة تشغيل هنا.',
      );
    }
    return const YoutubeTarget._(
      singleVideo: true,
      problem: 'ده لينك فيديو واحد. سيبه في تاب التنزيل، أو الصق لينك قناة أو قائمة تشغيل هنا.',
    );
  }

  // قناة بصيغة /channel/UC... : بنحوّلها لقائمة الرفع UU...
  if (segments.length >= 2 && segments.first == 'channel') {
    final channelId = segments[1];
    final uploads = uploadsPlaylistId(channelId);
    if (uploads == null) {
      return const YoutubeTarget._(problem: 'معرّف القناة في اللينك مش مظبوط.');
    }
    return YoutubeTarget.channel('https://www.youtube.com/playlist?list=$uploads');
  }

  // قناة بصيغة /@handle أو /c/name أو /user/name
  final String handlePath;
  if (segments.isNotEmpty && segments.first.startsWith('@')) {
    handlePath = segments.first;
  } else if (segments.length >= 2 && (segments.first == 'c' || segments.first == 'user')) {
    handlePath = '${segments.first}/${segments[1]}';
  } else if (segments.length == 1 && !segments.first.contains('.')) {
    // youtube.com/someName — الشكل القديم للأسماء المخصّصة.
    handlePath = segments.first;
  } else {
    return const YoutubeTarget._(
      problem: 'مش عارف أقرا اللينك ده كقناة أو قائمة تشغيل. جرّب لينك القناة من صفحتها.',
    );
  }
  return YoutubeTarget.channel('https://www.youtube.com/$handlePath/videos');
}

/// معرّف الفيديو في لينك يوتيوب، أو null لو اللينك مش فيديو يوتيوب.
///
/// كل أشكال اللينك اللي يوتيوب بيطلعها بترجع نفس المعرّف: لينك المشاركة
/// (`youtu.be/ID`)، ولينك المشاهدة (`watch?v=ID`)، والقصير (`shorts/ID`)،
/// والمضمّن (`embed/ID`)، والبث (`live/ID`)، وحتى لو اللينك جاي بباراميترات
/// زيادة زي `si=` أو `t=` أو `feature=share`.
/// صورة الفيديو من معرّفه، من غير أي نداء شبكة زيادة: يوتيوب بيخدمها
/// على نفس الرابط لكل فيديو. الصف بيستخدمها وهو بينزّل، قبل ما المحرك
/// يحفظ الصورة على الجهاز.
String youtubeThumbUrl(String? videoId) {
  final id = (videoId ?? '').trim();
  if (id.length != 11) return '';
  // المعرّف بيتكوّن من حروف وأرقام وشرطتين وتحتيّة بس.
  if (!RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)) return '';
  return 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
}

String? youtubeVideoId(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  var uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) {
    if (!text.contains('://')) uri = Uri.tryParse('https://$text');
    if (uri == null || uri.host.isEmpty) return null;
  }
  final host = uri.host.toLowerCase().replaceFirst('www.', '').replaceFirst('m.', '');
  final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
  if (host == 'youtu.be') {
    return segments.isEmpty ? null : _cleanVideoId(segments.first);
  }
  const youtubeHosts = {'youtube.com', 'music.youtube.com', 'youtube-nocookie.com'};
  if (!youtubeHosts.contains(host)) return null;
  final query = uri.queryParameters['v'];
  if (query != null && query.trim().isNotEmpty) return _cleanVideoId(query);
  if (segments.length >= 2) {
    const prefixed = {'shorts', 'embed', 'live', 'v', 'e'};
    if (prefixed.contains(segments.first)) return _cleanVideoId(segments[1]);
  }
  return null;
}

String? _cleanVideoId(String raw) {
  final id = raw.trim();
  // معرّفات يوتيوب 11 حرف من A-Z a-z 0-9 - _ والشرطة السفلية.
  if (!RegExp(r'^[A-Za-z0-9_-]{6,20}$').hasMatch(id)) return null;
  return id;
}

/// اللينك اللي بنبعته للمحرك: شكل واحد ثابت لكل فيديو يوتيوب.
///
/// كده الكاش في الكوتلن كمان بيشوف نفس المفتاح، والمحرك مايتسألش عن نفس
/// الفيديو مرتين بأشكال مختلفة.
String probeTargetUrl(String url) {
  final id = youtubeVideoId(url);
  if (id != null) return 'https://www.youtube.com/watch?v=$id';
  return url.trim();
}

/// مفتاح كاش الفحص: معرّف الفيديو لو يوتيوب، وإلا الرابط زي ما هو.
///
/// الفايدة: نفس الفيديو بيتفتح مرة واحدة بس من المحرك، سواء المستخدم لزق
/// لينك المشاركة ولا لينك المشاهدة ولا فتحه من تاب التنزيل.
String probeCacheKey(String url) {
  final id = youtubeVideoId(url);
  if (id != null) return 'yt:$id';
  return 'url:${url.trim()}';
}

/// معرّف قائمة الرفع لقناة: نفس المعرّف بس أول حرفين `UC` بيبقوا `UU`.
///
/// يوتيوب بيستخدم نفس الـ 22 حرف، والتغيير ده هو اللي بيخلي yt-dlp يشوف
/// الفيديوهات اللي تاب القناة بيخبيها.
String? uploadsPlaylistId(String channelId) {
  final id = channelId.trim();
  if (id.length < 20) return null;
  if (!id.startsWith('UC')) return null;
  return 'UU${id.substring(2)}';
}

/// نص الزرار الذهبي في شاشة النتائج.
String selectedButtonLabel(int count) =>
    count <= 0 ? 'اختار فيديو الأول' : 'نزّل المحدد ($count)';

/// سطر العدد فوق النتائج: بنقول إنه اللي جبناه، مش إجمالي القناة.
String fetchedCountLabel(int count) => count == 1 ? 'فيديو واحد' : '$count فيديو';

/// رسالة الخطأ العربية لحالة «يوتيوب طلب تأكيد إنك مش بوت».
///
/// المحرك بيبعتها بالعربي أصلًا، وده احتياط لو النص وصل بشكل تاني.
String? botChallengeMessage(String? raw) {
  final text = (raw ?? '').toLowerCase();
  if (text.isEmpty) return null;
  // نفس الحالة ممكن توصل بالعربي من الكوتلن (رسالة المحرك عن تأكيد البوت)
  // أو بالإنجليزي من رد المحرك الخام. الاتنين بيرجعوا نفس السطر الواحد.
  final looksLikeBot = text.contains('confirm you') ||
      text.contains('not a bot') ||
      text.contains('sign in to confirm') ||
      text.contains('cookies') ||
      text.contains('تأكيد إنك مش بوت') ||
      text.contains('مش روبوت');
  if (!looksLikeBot) return null;
  return 'يوتيوب طلب تأكيد إنك مش بوت. استنى شوية وافتح الرابط تاني، ولو VPN شغّال اقفله، وحدّث المحرك من الإعدادات لو المشكلة فضلت.';
}
