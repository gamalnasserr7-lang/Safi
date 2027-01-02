/// نتيجة «مشاركة» كما رجعت من الكوتلن: نجحت ولا لأ، وليه.
///
/// قبل كده كان الرد بوليان واحد، فأي فشل (مفيش تطبيق، الصلاحية اترفضت،
/// استثناء) كان بيظهر للمستخدم «مش لاقي الملف على الجهاز» — سبب غلط لملف
/// موجود. الكود هنا هو اللي بيتحول لجملة عربية واحدة صحيحة.
library;

class ShareOutcome {
  const ShareOutcome({required this.ok, this.err = '', this.detail = ''});

  final bool ok;

  /// كود الفشل من الكوتلن: no_path / no_uri / no_app / grant_failed / error.
  final String err;

  /// تفاصيل تقنية للتقرير، مش للمستخدم.
  final String detail;

  /// رد قديم (بوليان) أو خريطة ناقصة: بنقرا الاتنين.
  factory ShareOutcome.fromRaw(Object? raw) {
    if (raw is bool) return ShareOutcome(ok: raw);
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final ok = map['ok'] == '1' || map['ok'] == true;
      return ShareOutcome(
        ok: ok,
        err: (map['err'] as String?) ?? '',
        detail: (map['detail'] as String?) ?? '',
      );
    }
    return const ShareOutcome(ok: false, err: 'error');
  }
}

/// الجملة اللي المستخدم بيقراها لما المشاركة تفشل.
///
/// كل كود ليه جملة: «مفيش تطبيق يستقبل الملف» مش زي «الملف نفسه مش موجود»،
/// والاتنين مش زي «حصل خطأ».
String shareFailureMessage(ShareOutcome outcome) {
  switch (outcome.err) {
    case 'no_path':
      return 'مسار الملف مش معروف.';
    case 'no_uri':
      return 'مش لاقي الملف على الجهاز، يمكن اتمسح.';
    case 'no_app':
      return 'مفيش تطبيق على الجهاز يستقبل الملف ده.';
    case 'grant_failed':
      return 'التطبيق اللي اخترته ماقدرش يقرا الملف. جرّب تطبيق تاني.';
    default:
      return 'المشاركة ماحصلتش. جرّب تاني.';
  }
}
