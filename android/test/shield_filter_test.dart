import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/browser_policy.dart';
import 'package:safi_app/services/shield_filter.dart';

void main() {
  group('التطبيع', () {
    test('الألف والياء والتاء المربوطة', () {
      expect(shieldNormalise('إباحي'), shieldNormalise('اباحي'));
      expect(shieldNormalise('إباحية'), shieldNormalise('اباحيه'));
      expect(shieldNormalise('على'), shieldNormalise('علي'));
    });

    test('التشكيل والتطويل والمحارف الصفرية', () {
      expect(shieldNormalise('سِكْس'), 'سكس');
      expect(shieldNormalise('سـكـس'), 'سكس');
      expect(shieldNormalise('س\u200Bك\u200Bس'), 'سكس');
    });

    test('الفواصل والحروف المكررة', () {
      expect(shieldNormalise('س.ك.س'), shieldNormalise('س ك س'));
      expect(shieldNormalise('s-e-x'), 's e x');
      expect(shieldNormalise('sexxx'), 'sex');
      expect(shieldNormalise('PORN'), 'porn');
    });
  });

  group('الحجب: عربي', () {
    test('كلمة صريحة بالعربي', () {
      expect(shieldCheck('سكس').blocked, isTrue);
      expect(shieldCheck('افلام اباحية').blocked, isTrue);
    });

    test('مشوّشة بالتشكيل والتطويل والفواصل', () {
      expect(shieldCheck('سِكْس').blocked, isTrue);
      expect(shieldCheck('سـكـس').blocked, isTrue);
      expect(shieldCheck('س ك س').blocked, isTrue);
      expect(shieldCheck('س.ك.س').blocked, isTrue);
    });
  });

  group('الحجب: إنجليزي وفرانكو', () {
    test('إنجليزي عادي ومكرر', () {
      expect(shieldCheck('porn').blocked, isTrue);
      expect(shieldCheck('PORN videos').blocked, isTrue);
      expect(shieldCheck('free porn').blocked, isTrue);
      expect(shieldCheck('nudee').blocked, isTrue);
    });

    test('مشوّش بفواصل وحروف متباعدة', () {
      expect(shieldCheck('p-o-r-n').blocked, isTrue);
      expect(shieldCheck('p.o.r.n').blocked, isTrue);
      expect(shieldCheck('s e x').blocked, isTrue);
    });

    test('فرانكو', () {
      expect(shieldCheck('seks').blocked, isTrue);
      expect(shieldCheck('sharmota').blocked, isTrue);
      expect(shieldCheck('nyak').blocked, isTrue);
    });
  });

  group('النطاقات', () {
    test('نطاق محجوب وسب-دومين', () {
      expect(shieldCheck('https://www.pornhub.com/view').blocked, isTrue);
      expect(shieldCheck('https://x.xvideos.com/a').blocked, isTrue);
      expect(shieldCheck('pornhub.com').blocked, isTrue);
      expect(shieldCheck('m.pornhub.com/v').blocked, isTrue);
      expect(shieldCheck('https://onlyfans.com/user').blocked, isTrue);
    });

    test('نطاق مشابه مابيتحجبش بالغلط', () {
      expect(shieldCheck('https://notpornhub.com/x').blocked, isFalse);
      expect(shieldCheck('https://pornhub.com.evil.example/x').blocked, isFalse);
      expect(shieldCheck('https://example.com/porn').blocked, isTrue,
          reason: 'الكلمة في المسار لسه محجوبة بالكلمة');
    });

    test('السبب بيبان: نطاق ولا كلمة', () {
      expect(shieldCheck('https://pornhub.com').reason, ShieldReason.domain);
      expect(shieldCheck('porn').reason, ShieldReason.term);
      expect(shieldCheck('فيديو تعليمي').reason, ShieldReason.none);
    });
  });

  group('السياق الحميد مابيتحجبش', () {
    test('طبّي وأكاديمي وفتوى وأخبار وتعافي', () {
      expect(shieldCheck('أعراض المرض الجنسي طبي').blocked, isFalse);
      expect(shieldCheck('حكم الشرع في الإباحية فتوى').blocked, isFalse);
      expect(shieldCheck('دراسة عن الإدمان تعافي').blocked, isFalse);
      expect(shieldCheck('news report about adult industry').blocked, isFalse);
      expect(shieldCheck('medical treatment for sexual health').blocked, isFalse);
      expect(shieldCheck('توعية الأطفال وحمايتهم').blocked, isFalse);
    });

    test('السياق مابينفعش لوحده من غير كلمة محجوبة', () {
      expect(shieldCheck('درس رياضيات').blocked, isFalse);
      expect(shieldCheck('قرآن').blocked, isFalse);
    });
  });

  group('مطابقة حدود الكلمة', () {
    test('substring مش بيتحجب', () {
      expect(shieldCheck('class').blocked, isFalse);
      expect(shieldCheck('essex').blocked, isFalse);
      expect(shieldCheck('sussex news').blocked, isFalse);
      expect(shieldCheck('analysis').blocked, isFalse);
    });

    test('كلام عادي كتير مابيتحجبش', () {
      for (final query in <String>[
        'قرآن كريم',
        'درس المونتاج من الصفر',
        'أخبار مصر اليوم',
        'كيف أتعلم البرمجة',
        'cat videos',
        'flutter tutorial',
        'محمد رمضان',
      ]) {
        expect(shieldCheck(query).blocked, isFalse, reason: query);
      }
    });
  });

  group('الاقتراحات', () {
    test('المحجوب بيتشال قبل العرض', () {
      final clean = scrubSuggestions(<String>[
        'cat videos',
        'porn hub',
        'سكس',
        'cats meowing',
      ]);
      expect(clean, <String>['cat videos', 'cats meowing']);
    });

    test('قايمة فاضية', () {
      expect(scrubSuggestions(const <String>[]), isEmpty);
    });
  });

  // ثقوب كانت مفتوحة: الليت، ونقطة يونيكود، ونقطة في آخر النطاق، والنسبة.
  group('الثقوب المسدودة', () {
    test('ليت في الكلمة الإنجليزية', () {
      expect(shieldCheck('p0rn').blocked, isTrue);
      expect(shieldCheck('s3x').blocked, isTrue);
      expect(shieldCheck('n1ke').blocked, isFalse);
    });

    test('ليت في النطاق', () {
      expect(shieldCheck('p0rnhub.com').blocked, isTrue);
      expect(shieldCheck('https://xv1deos.com/watch').blocked, isTrue);
    });

    test('نقطة يونيكود ونقطة زايدة في آخر النطاق', () {
      expect(shieldCheck('pornhub\u3002com').blocked, isTrue);
      expect(shieldCheck('https://pornhub.com./x').blocked, isTrue);
    });

    test('ترميز النسبة المئوية', () {
      expect(shieldCheck('p%6Frnhub.com').blocked, isTrue);
      expect(shieldCheck('س%20ك%20س').blocked, isTrue);
    });

    test('همزة وياء عربية', () {
      expect(shieldCheck('سؤال سكس').blocked, isTrue);
      expect(shieldCheck('مثير للشهوة').blocked, isTrue);
    });

    test('معرّف فيديو مش بيتحجب', () {
      // ١١ حرف base64url: مطابقة الكلمات عليه كانت بتحجب روابط سليمة.
      expect(shieldCheck('https://www.youtube.com/watch?v=dQw4w9WgXcQ').blocked, isFalse);
      expect(shieldCheck('https://youtu.be/aB3dEfGh1Jk').blocked, isFalse);
      // ومعرّف طويل في الاستعلام برضه.
      expect(
        shieldCheck('https://example.com/x?token=AbCdEf123456').blocked,
        isFalse,
      );
      // لكن كلمة محجوبة قصيرة في المسار بتتحجب عادي.
      expect(shieldCheck('https://example.com/porn/video').blocked, isTrue);
    });

    test('ترميز مزدوج', () {
      // %25D8%B3 بيفك مرة لـ%D8%B3 ومرة تانية لـ«س». تمريرتين بالكتير،
      // فمفيش لفّ ولا فك ترميز زيادة على نص المستخدم.
      expect(
        shieldCheck('https://example.com/?q=%25D8%25B3%25D9%2583%25D8%25B3').blocked,
        isTrue,
      );
      // %2568entai بيفك لـ%68entai وبعدها لـhentai.
      expect(shieldCheck('https://example.com/?q=%2568entai').blocked, isTrue);
    });

    test('نطاق punycode', () {
      // xn--ygba1c = «سكس»: لولا الفك، الليبل شكله معرّف غامض وبيعدّي.
      expect(shieldCheck('https://xn--ygba1c.com/').blocked, isTrue);
      expect(shieldCheck('https://xn--ygba1c.com./watch').blocked, isTrue);
      // ونطاق عربي سليم بيفضل ماشي.
      expect(shieldCheck('https://xn--mgbh0fb.com/').blocked, isFalse);
    });

    test('روابط سليمة بمعرّفات عشوائية', () {
      for (final url in <String>[
        'https://example.com/?utm_source=news&utm_campaign=launch',
        'https://example.com/article?token=eyJhbGciOiJIUzI1NiJ9',
        'https://cdn.example.com/file/9f8A7b6C5d4E3f2A1b0C/manifest.json',
      ]) {
        expect(shieldCheck(url).blocked, isFalse, reason: url);
      }
    });

    test('كل تنقّل بيفحص من جديد، والتحويل لنطاق محجوب بيترفض', () {
      // onNavigationRequest بيتبعت لكل طلب، فالتحويل بيدخل هنا زي أي عنوان.
      expect(BrowserPolicy.decide('https://pornhub.com/x'), BrowserNavDecision.ignore);
      expect(
        BrowserPolicy.decide('https://xn--ygba1c.com/'),
        BrowserNavDecision.ignore,
      );
      expect(BrowserPolicy.decide('https://example.com/x'), BrowserNavDecision.follow);
    });

    test('كلام عادي مش بيتحجب', () {
      for (final text in <String>['class', 'mp3', 'تحليل', 'سكر', 'cactus']) {
        expect(shieldCheck(text).blocked, isFalse, reason: text);
      }
    });
  });
}
