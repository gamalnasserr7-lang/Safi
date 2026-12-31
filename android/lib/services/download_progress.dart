/// تحويل نسبة المحرك لنسبة الشريط، والمراحل اللي بعد النقل.
///
/// القاعدة اللي المستخدم بيحس بيها: الشريط بيمشي ٠..٩٩ خلال النقل، وبيثبت
/// على ٩٩ بس وهو بيدمج أو بيقص أو بيظهر، وبيوصل ١٠٠ لما الملف النهائي
/// يتنشر ويتأكد. قبل كده كان في سقف ٩٠ وبعده مفيش حاجة تملأ الباقي،
/// فالشريط كان بيقف عند ٩٠ ويبان واقف.
library;

/// أقصى نسبة خلال النقل. الـ١٠٠ محجوزة للحظة النشر.
const double transferCeiling = 99.0;

/// نسبة الشريط من نسبة المحرك (٠..١٠٠)، مضمونة إنها ماتعديش ٩٩.
double transferPercent(double rawPercent) {
  if (rawPercent.isNaN) return 0;
  if (rawPercent <= 0) return 0;
  if (rawPercent >= 100) return transferCeiling;
  return rawPercent.clamp(0, 100) * (transferCeiling / 100.0);
}

/// نسبة الشريط من بايتات حقيقية: (اللي نزل) / (الإجمالي) * ٩٩.
///
/// لما يكون في مسارين (فيديو وصوت) بنجمع الاتنين — قبل كده كل مسار كان
/// بيحرّك الشريط لوحده فالرقم كان بيقفز ويقف.
double bytesPercent({
  required int done,
  required int total,
}) {
  if (total <= 0) return 0;
  final ratio = (done / total).clamp(0.0, 1.0);
  return ratio * transferCeiling;
}

/// مراحل الشغل المحلي بعد النقل. النسبة ثابتة على ٩٩ والكلمة بتتغير.
enum PostStage { none, merge, trim, burn, finalize }

/// كود المرحلة اللي بييجي من الكوتلن.
PostStage postStageFromCode(String? code) {
  switch ((code ?? '').trim().toLowerCase()) {
    case 'merge':
      return PostStage.merge;
    case 'trim':
      return PostStage.trim;
    case 'burn':
      return PostStage.burn;
    case 'final':
    case 'finalize':
    case 'publish':
      return PostStage.finalize;
    default:
      return PostStage.none;
  }
}

/// الجملة اللي المستخدم بيقراها وهو مستني.
String postStageLabel(PostStage stage) {
  switch (stage) {
    case PostStage.merge:
      return 'بيدمج الصوت والصورة…';
    case PostStage.trim:
      return 'بيقص الفيديو…';
    case PostStage.burn:
      return 'بيظهر الترجمة…';
    case PostStage.finalize:
      return 'بيجهّز الملف النهائي…';
    case PostStage.none:
      return '';
  }
}
