import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/youtube_links.dart';

void main() {
  group('تحويل لينك يوتيوب', () {
    test('قائمة تشغيل بتفضل زي ما هي', () {
      final target = parseYoutubeTarget(
        'https://www.youtube.com/playlist?list=PL1234567890',
      );
      expect(target.ok, isTrue);
      expect(target.url, 'https://www.youtube.com/playlist?list=PL1234567890');
    });

    test('قناة بصيغة channel بتتحول لقائمة الرفع UU', () {
      final target = parseYoutubeTarget(
        'https://www.youtube.com/channel/UCabcdefghijklmnopqrstuv',
      );
      expect(target.ok, isTrue);
      expect(target.url, 'https://www.youtube.com/playlist?list=UUabcdefghijklmnopqrstuv');
    });

    test('قناة بصيغة @handle بتاخد /videos', () {
      final target = parseYoutubeTarget('https://www.youtube.com/@montage-school');
      expect(target.ok, isTrue);
      expect(target.url, 'https://www.youtube.com/@montage-school/videos');
      expect(target.isChannel, isTrue);
    });

    test('لينك من غير https بيتصلح لوحده', () {
      final target = parseYoutubeTarget('youtube.com/@safi');
      expect(target.ok, isTrue);
      expect(target.url, 'https://www.youtube.com/@safi/videos');
    });

    test('صيغة c و user القديمة بتشتغل', () {
      expect(
        parseYoutubeTarget('https://www.youtube.com/c/SomeName').url,
        'https://www.youtube.com/c/SomeName/videos',
      );
      expect(
        parseYoutubeTarget('https://www.youtube.com/user/oldname').url,
        'https://www.youtube.com/user/oldname/videos',
      );
    });

    test('لينك فيه كلام زيادة بياخد أول لينك بس', () {
      final target = parseYoutubeTarget('شوف القناة دي https://www.youtube.com/@x');
      expect(target.ok, isTrue);
      expect(target.url, 'https://www.youtube.com/@x/videos');
    });

    test('فيديو واحد بيترفض برسالة واضحة', () {
      final target = parseYoutubeTarget('https://www.youtube.com/watch?v=abcdefghijk');
      expect(target.ok, isFalse);
      expect(target.singleVideo, isTrue);
      expect(target.problem, contains('فيديو واحد'));
    });

    test('لينك youtu.be القصير فيديو واحد كمان', () {
      final target = parseYoutubeTarget('https://youtu.be/abcdefghijk');
      expect(target.ok, isFalse);
      expect(target.singleVideo, isTrue);
    });

    test('موقع تاني بيترفض', () {
      final target = parseYoutubeTarget('https://vimeo.com/12345');
      expect(target.ok, isFalse);
      expect(target.problem, contains('مش من يوتيوب'));
    });

    test('خانة فاضية برسالة عربية', () {
      final target = parseYoutubeTarget('   ');
      expect(target.ok, isFalse);
      expect(target.problem, contains('الصق لينك'));
    });

    test('كلام مش لينك خالص بيترفض', () {
      final target = parseYoutubeTarget('مدرسة المونتاج');
      expect(target.ok, isFalse);
      expect(target.problem, isNotNull);
    });
  });

  group('معرّف قائمة الرفع', () {
    test('UC بيتحول لـ UU', () {
      expect(uploadsPlaylistId('UCabcdefghijklmnopqrstuv'), 'UUabcdefghijklmnopqrstuv');
    });

    test('معرّف قصير أو مش UC بيترفض', () {
      expect(uploadsPlaylistId('UC123'), isNull);
      expect(uploadsPlaylistId('PLabcdefghijklmnopqrstuv'), isNull);
    });
  });

  group('نصوص الشاشة', () {
    test('نص الزرار بيتغيّر مع العدد', () {
      expect(selectedButtonLabel(0), 'اختار فيديو الأول');
      expect(selectedButtonLabel(5), 'نزّل المحدد (5)');
    });

    test('سطر العدد بيقول اللي جبناه', () {
      expect(fetchedCountLabel(1), 'فيديو واحد');
      expect(fetchedCountLabel(50), '50 فيديو');
    });
  });

  group('رسالة تأكيد البوت', () {
    test('نص يوتيوب بيتحوّل لرسالة عربية', () {
      final message = botChallengeMessage('Sign in to confirm you are not a bot');
      expect(message, isNotNull);
      expect(message, contains('مش بوت'));
    });

    test('أي خطأ تاني بيعدي زي ما هو', () {
      expect(botChallengeMessage('HTTP Error 404'), isNull);
      expect(botChallengeMessage(null), isNull);
    });
  });

  test('رسالة البوت بالعربي اللي جاية من الكوتلن بتتحوّل لنفس السطر الواحد', () {
    // النص ده بالحرف اللي الكوتلن بيبعته في مسار البحث.
    const fromKotlin = 'يوتيوب طلب تأكيد إنك مش بوت. حدّث المحرك من الإعدادات، واستنى شوية، وجرّب تاني.';
    final mapped = botChallengeMessage(fromKotlin);
    expect(mapped, isNotNull);
    expect(mapped, contains('VPN'));
    // ومفيش ازدواج: نفس السطر مهما كانت اللغة اللي جاية منها.
    expect(mapped, botChallengeMessage('Sign in to confirm you are not a bot'));
  });
}
