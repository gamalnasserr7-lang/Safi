/// كولداون الترجمات: 429 من مصدر الترجمة مش «مفيش ترجمة».
///
/// القاعدة: المفتاح = هوست + مسار (كود اللغة)، والكولداون بيقفل المحاولات
/// على نفس المفتاح لشوية بدل ما نضرب السيرفر تاني وناخد 429 تاني. الرسالة
/// اللي المستخدم بيشوفها مختلفة عن «مفيش ترجمة»، لأن ده حد مؤقت مش غياب.
library;

/// مدة الكولداون بعد 429. أطول بعد كل تكرار.
/// أول قفل قصير: 429 واحدة مش سبب تقفل الترجمة ٣ دقايق. التصاعد بعد كده
/// بيمنع ضرب السيرفر بلا داعي.
const Duration subtitleCooldownBase = Duration(seconds: 45);
const Duration subtitleCooldownMax = Duration(minutes: 30);

/// رسالة المستخدم لما المصدر بيرفض مؤقتًا.
const String subtitleRateLimitedMessage =
    'الترجمة مش متاحة دلوقتي من المصدر، جرّب بعد شوية.';

class SubtitleCooldown {
  SubtitleCooldown({this.base = subtitleCooldownBase, this.max = subtitleCooldownMax});

  final Duration base;
  final Duration max;

  /// مفتاح → وقت انتهاء الكولداون، وعدد المرات المتتالية.
  final Map<String, DateTime> _until = <String, DateTime>{};
  final Map<String, int> _hits = <String, int>{};

  /// مفتاح من هوست الرابط وكود المسار: نفس اللغة على هوست تاني مش مقفولة.
  ///
  /// [translated] بتفصل الطلب المترجَم (tlang=) عن المسار الأصلي: يوتيوب
  /// بيرفض الترجمات المترجَمة بسرعة، والمسار الأصلي بيفضل شغّال. القفل
  /// المشترك كان بيمنع الاتنين مع بعض.
  static String keyFor({
    required String url,
    required String trackCode,
    bool translated = false,
  }) {
    final host = Uri.tryParse(url.trim())?.host.toLowerCase() ?? 'unknown';
    final code = trackCode.trim().toLowerCase().replaceAll('_', '-');
    final primary = code.isEmpty ? 'und' : code.split('-').first;
    return '$host|$primary${translated ? '|tlang' : ''}';
  }

  /// لسه في الكولداون؟ بيرجّع الثواني الباقية (٠ = مسموح).
  int secondsLeft(String key, DateTime now) {
    final until = _until[key];
    if (until == null) return 0;
    final left = until.difference(now).inSeconds;
    if (left <= 0) {
      _until.remove(key);
      return 0;
    }
    return left;
  }

  bool isCoolingDown(String key, DateTime now) => secondsLeft(key, now) > 0;

  /// 429 اتسجل: بيرجّع مدة الكولداون بالثواني.
  int register429(String key, DateTime now) {
    final hits = (_hits[key] ?? 0) + 1;
    _hits[key] = hits;
    var wait = base * (1 << (hits - 1).clamp(0, 6));
    if (wait > max) wait = max;
    _until[key] = now.add(wait);
    return wait.inSeconds;
  }

  /// نجاح بيمسح العدّاد، فالمرة الجاية بتبدأ من الأساس.
  void registerSuccess(String key) {
    _hits.remove(key);
    _until.remove(key);
  }

  void clear() {
    _until.clear();
    _hits.clear();
  }
}
