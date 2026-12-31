/// تحويل نسبة المحرك لنسبة الشريط، والمراحل اللي بعد النقل.
///
/// القاعدة اللي المستخدم بيحس بيها: الشريط بيمشي ٠..٩٩ خلال النقل، وبيثبت
/// على ٩٩ بس وهو بيدمج أو بيقص أو بيظهر، وبيوصل ١٠٠ لما الملف النهائي
/// يتنشر ويتأكد. قبل كده كان في سقف ٩٠ وبعده مفيش حاجة تملأ الباقي،
/// فالشريط كان بيقف عند ٩٠ ويبان واقف.
library;

/// أقصى نسبة خلال النقل. الـ١٠٠ محجوزة للحظة النشر.
const double transferCeiling = 99.0;

/// سطر المرحلة المحلية: اسمها، ومعاها نسبتها لو المرحلة بعتت نسبة.
///
/// الشريط الأساسي بيفضل على ٩٩ في المرحلة دي، فالرقم هنا هو اللي بيورّي إن
/// في شغل بيحصل — من غير ما الشريط ينزل من ٩٩ لصفر ويبان كأن التنزيل رجع.
String postStageLine(String stage, double? percent) {
  if (stage.isEmpty || percent == null) return stage;
  return '$stage ${percent.toStringAsFixed(0)}%';
}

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

/// سرعة النقل من البايتات والوقت الفعلي (بايت/ثانية).
///
/// المسار المباشر (HTTP) مابيجيبش سرعة من المحرك، فبنحسبها من نفس البايتات
/// اللي بتيجي — من غيرها الصف بيفضل على ٠% من غير سرعة ولا وقت باقي.
double transferSpeed({required int done, required Duration elapsed}) {
  final ms = elapsed.inMilliseconds;
  if (done <= 0 || ms <= 0) return 0;
  return done * 1000 / ms;
}

/// الوقت الباقي بالثواني من السرعة الحالية. null لما يبقى مفيش سرعة أو
/// إجمالي معروف — الصف بيسيب الخانة فاضية بدل ما يخمّن.
int? transferEta({
  required int done,
  required int total,
  required double speed,
}) {
  if (speed <= 0 || total <= 0) return null;
  final left = total - done;
  if (left <= 0) return 0;
  return (left / speed).ceil();
}

/// سرعة متجدّدة على نافذة زمنية قصيرة.
///
/// السرعة المتوسطة (إجمالي/الوقت) مابتوصلش صفر أبدًا، فالنقل الواقف كان
/// بيبان شغّال برقم ثابت. النافذة دي بتنسى الأقدم، فالسرعة بترجع صفر لما
/// البايتات تقف — والصف بيقول «واقف» بدل ما يفضل يطمن المستخدم غلط.
class SpeedMeter {
  SpeedMeter({this.window = const Duration(seconds: 3)});

  final Duration window;
  final List<(Duration, int)> _samples = <(Duration, int)>[];

  /// عيّنة جديدة: الوقت من بداية النقل، وإجمالي البايتات لحد دلوقتي.
  void add({required Duration at, required int bytes}) {
    _samples.add((at, bytes));
    final cutoff = at - window;
    while (_samples.length > 1 && _samples.first.$1 < cutoff) {
      _samples.removeAt(0);
    }
  }

  /// بايت/ثانية على النافذة، أو صفر لو مفيش حركة كفاية.
  double get bytesPerSecond {
    if (_samples.length < 2) return 0;
    final first = _samples.first;
    final last = _samples.last;
    final ms = (last.$1 - first.$1).inMilliseconds;
    final delta = last.$2 - first.$2;
    if (ms <= 0 || delta <= 0) return 0;
    return delta * 1000 / ms;
  }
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
