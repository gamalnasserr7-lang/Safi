import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/title_clean.dart';

/// العنوان اللي بيتعرض لازم يكون اسم فيديو، مش نص صفحة ممسوح.
void main() {
  group('عناوين فيسبوك', _facebookCases);
  test('الحالة اللي في السكرين شوت: عدّادات ورابط بدل الاسم', () {
    final title = cleanMediaTitle(
      '56K views · 1.6K reactions | https://www.youtube.com/watch?v=abc',
      source: 'facebook',
      durationSeconds: 31,
    );
    expect(title, 'فيسبوك · 0:31');
    expect(title.contains('views'), isFalse);
    expect(title.contains('http'), isFalse);
  });

  test('عدّادات في الأول والاسم بعدها: الاسم بيفضل لوحده', () {
    expect(
      cleanMediaTitle('1.2M views · 3K reactions | مقطع مضحك جدًا', source: 'facebook'),
      'مقطع مضحك جدًا',
    );
    expect(
      cleanMediaTitle('‏٥٦ ألف مشاهدة · ١.٦ ألف تفاعل | فيديو من الشارع', source: 'facebook'),
      'فيديو من الشارع',
    );
  });

  test('عدّاد في الآخر بيتشال كمان', () {
    expect(cleanMediaTitle('مقطع مضحك | 1.2M views', source: 'facebook'), 'مقطع مضحك');
  });

  test('رابط ملزوق في النص بيتشال من غير ما يمسح الاسم', () {
    expect(
      cleanMediaTitle('أحمد بيشرح المونتاج https://www.youtube.com/watch?v=x للمبتدئين'),
      'أحمد بيشرح المونتاج للمبتدئين',
    );
  });

  test('عنوان عادي مايتغيّرش', () {
    for (final title in <String>[
      'Rick Astley - Never Gonna Give You Up (Official Video) (4K Remaster)',
      'طريقة عمل القهوة مثل الكافيهات',
      'Top 10 views in 2024',
      'مراجعة جهاز سامسونج الجديد: كل حاجة عايز تعرفها',
      'الحلقة ١٢ — نهاية الموسم',
    ]) {
      expect(cleanMediaTitle(title), title, reason: title);
    }
  });

  test('مفيش اسم خالص: اسم الصفحة، وبعده اسم الموقع والمدة', () {
    expect(
      cleanMediaTitle('12K views', uploader: 'صفحة الأخبار', source: 'facebook', durationSeconds: 95),
      'صفحة الأخبار · 1:35',
    );
    expect(
      cleanMediaTitle('https://www.facebook.com/watch/?v=123', source: 'facebook'),
      'فيسبوك',
    );
    expect(cleanMediaTitle('', source: 'youtube', durationSeconds: 3725), 'يوتيوب · 1:02:05');
    expect(cleanMediaTitle(null), 'فيديو');
    expect(cleanMediaTitle('56K views', durationSeconds: 0), 'فيديو');
  });

  test('نقط وشرطات معلّقة من نص مقصوص بتتشال', () {
    expect(cleanMediaTitle('...56K views · 1.6K reactions', source: 'facebook'), 'فيسبوك');
    expect(cleanMediaTitle('… | اسم الفيديو'), 'اسم الفيديو');
  });

  test('اسم الصفحة اللي هو رابط مايتعرضش', () {
    expect(
      cleanMediaTitle('56K views', uploader: 'https://facebook.com/page', source: 'facebook'),
      'فيسبوك',
    );
  });
}

// شاشة التنزيلات في ١٤٩ عرضت عنوان كارت فيه عدّادات فيسبوك في أوله:
// «1.5K reactions · 56K views | …». الكارت كان بيعرض العنوان الخام،
// والتنضيف كان موجود ومش مستخدم في مسار التنزيل.
void _facebookCases() {
  test('عدّادات فيسبوك بتتشال من عنوان الكارت', () {
    expect(
      displayTitle('1.5K reactions · 56K views | اسم الفيديو الحقيقي'),
      'اسم الفيديو الحقيقي',
    );
    expect(displayTitle('230 views · 12 likes | فيديو تاني'), 'فيديو تاني');
    expect(displayTitle('3.2M views | ثالث'), 'ثالث');
  });

  test('عدّادات بأرقام عربية بتتشال كمان', () {
    expect(
      displayTitle('١.٥ ألف تفاعل · ٥٦ ألف مشاهدة | رابع'),
      'رابع',
    );
  });

  test('عنوان من غير عدّادات بيفضل زي ما هو', () {
    expect(displayTitle('درس المونتاج من الصفر'), 'درس المونتاج من الصفر');
  });

  // نصوص المستخدم من الجهاز بالظبط (vc106): الكارت كان بيعرضهم زي ما هم.
  test('عدّاد مشاهدات وتفاعلات قبل البايب بيتشال (نص المستخدم)', () {
    expect(
      displayTitle('55K views · 454 reactions | سايبر'),
      'سايبر',
    );
  });

  test('تفاعلات ومشاركات قبل البايب بيتشالوا (نص المستخدم)', () {
    expect(
      displayTitle('6.3K reactions · 221 shares | الدرس الأول'),
      'الدرس الأول',
    );
  });

  test('نقط مقصوصة في آخر العنوان بتتشال', () {
    expect(displayTitle('55K views · 454 reactions | سايبر ...'), 'سايبر');
  });
}
