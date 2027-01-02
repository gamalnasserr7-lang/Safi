/// قواعد المشغّل الصافية: كل حاجة ليها قرار واحد بيتحسب هنا، والواجهة
/// بترسمه. الحاجات دي بتتختبر من غير جهاز ومن غير فيديو حقيقي، وده الفرق
/// بين «الشكل موجود» و«القرار صح».
library;

/// سرعات التشغيل بالترتيب اللي الزرار بيلف بيه.
const List<double> playerSpeeds = <double>[0.5, 0.75, 1, 1.25, 1.5, 2];

/// السرعة اللي بعد [current] في اللفة (بترجع لأول واحدة بعد الآخر).
double nextSpeed(double current) {
  final index = playerSpeeds.indexWhere((s) => (s - current).abs() < 0.001);
  if (index == -1) return 1;
  return playerSpeeds[(index + 1) % playerSpeeds.length];
}

/// «1X» / «1.5X» — الشكل اللي بيظهر على الزرار.
String speedLabel(double speed) {
  final text = speed == speed.roundToDouble()
      ? speed.toStringAsFixed(0)
      : speed.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return '${text}X';
}

/// الوقت اللي تحت الإصبع/على طرفي الشريط: mm:ss، وبـh:mm:ss لو الساعة
/// عدّت. الساعات بتظهر بس لما يكون فيه ساعة فعلًا — «0:05:12» ضوضاء.
String playerClock(Duration position) {
  final total = position.isNegative ? 0 : position.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:$mm:$ss';
  return '$minutes:$ss';
}

/// التكرار: مقفول → المقطع ده → الكل → مقفول.
enum PlayerRepeat { off, one, all }

PlayerRepeat nextRepeat(PlayerRepeat mode) => switch (mode) {
      PlayerRepeat.off => PlayerRepeat.one,
      PlayerRepeat.one => PlayerRepeat.all,
      PlayerRepeat.all => PlayerRepeat.off,
    };

/// المؤشر اللي بيبان جنب الزرار: مفيش للمقفول، «1» للمقطع، «الكل» للقايمة.
String repeatLabel(PlayerRepeat mode) => switch (mode) {
      PlayerRepeat.off => '',
      PlayerRepeat.one => '1',
      PlayerRepeat.all => 'الكل',
    };

/// حالة الصوت: الكتم بيسيب المستوى زي ما هو، والفك بيرجّعه.
///
/// قبل كده كان الكتم بيصفّر الصوت، والفك بيرجّعه ١.٠ — يعني اللي كان سايب
/// الصوت على ٣٠٪ كان بيرجعله ١٠٠٪ بعد كتمة واحدة.
class VolumeState {
  const VolumeState({this.level = 1.0, this.muted = false});

  final double level;
  final bool muted;

  /// الصوت الفعلي اللي بيتبعت للمشغّل.
  double get effective => muted ? 0 : level;

  /// كتم/فك. الفك بيرجّع المستوى اللي كان قبل الكتم، ومش بيرفع الصوت.
  VolumeState toggled() {
    if (muted) {
      return VolumeState(level: level <= 0.001 ? 0.7 : level, muted: false);
    }
    return VolumeState(level: level, muted: true);
  }

  VolumeState withLevel(double value) =>
      VolumeState(level: value.clamp(0.0, 1.0), muted: false);
}

/// نتيجة «التالي/السابق»: مكان جديد في القايمة، أو لا شيء لو على الحد.
///
/// [repeatAll] بيخلي اللفة تكمل من الطرف التاني. من غيرها الزرار بيتقفل
/// عند الحد (والواجهة بتبطّله)، ومابنلفّش لآخر القايمة من غير ما المستخدم
/// يطلب ده.
int? stepTrack(int index, int delta, int length, {required bool repeatAll}) {
  if (length <= 0) return null;
  final next = index + delta;
  if (next >= 0 && next < length) return next;
  if (!repeatAll) return null;
  return (next % length + length) % length;
}

/// هل الزرار بيتقفل؟ (الحد من غير تكرار)
bool trackStepDisabled(int index, int delta, int length, {required bool repeatAll}) =>
    stepTrack(index, delta, length, repeatAll: repeatAll) == null;

/// آخر المقطع خلص: نعمل إيه؟
/// - مقفول: نقف عند الآخر.
/// - المقطع: نرجع لأول المقطع ونكمّل.
/// - الكل: نروح للي بعده، ولو كنا في الآخر نلف للأول.
enum EndOfTrack { stop, replaySame, nextTrack }

EndOfTrack onTrackEnded(PlayerRepeat mode) => switch (mode) {
      PlayerRepeat.off => EndOfTrack.stop,
      PlayerRepeat.one => EndOfTrack.replaySame,
      PlayerRepeat.all => EndOfTrack.nextTrack,
    };

/// الخروج من التطبيق بيوقف الصوت امتى؟
///
/// القاعدة اللي المستخدم بيطلبها: الصوت بيكمل لو «صوت في الخلفية» شغّال أو
/// الـPiP مفتوح. لو الاتنين مقفولين، الخروج بيوقف. غير كده بيبقى فيه صوت
/// شغّال من غير ما حد شايفه — أو أسوأ، صوتين.
bool shouldPauseOnBackground({
  required bool backgroundAudio,
  required bool pipActive,
}) => !backgroundAudio && !pipActive;

/// مين اللي بيشغّل الصوت لما التطبيق يروح للخلفية.
enum BackgroundAudioRoute {
  /// مفيش حاجة بتشتغل: مفيش قرار.
  nothing,

  /// «صوت في الخلفية» مقفول: بنوقف زي الأول.
  pauseEngine,

  /// المشغّل اللي في الـengine بيقف، والخدمة الأمامية بتكمّل الصوت من نفس
  /// الموضع. ده اللي بيخلي القفل مايقطعش الصوت: المشغّل بقى في الخدمة.
  handOffToService,

  /// الخدمة مش متاحة (أو الملف على الجهاز ومش عايزين نعيد فتحه): بنسيب
  /// الـengine شغّال ونتمنى إن النظام مايقتلهوش.
  keepEngine,
}

BackgroundAudioRoute backgroundAudioRoute({
  required bool backgroundAudio,
  required bool pipActive,
  required bool playing,
  required bool serviceReady,
}) {
  if (!playing) return BackgroundAudioRoute.nothing;
  // نافذة صورة في صورة: النشاط لسه ظاهر، فالـengine بيتحمّل مسؤوليته.
  if (pipActive) return BackgroundAudioRoute.keepEngine;
  if (!backgroundAudio) return BackgroundAudioRoute.pauseEngine;
  if (!serviceReady) return BackgroundAudioRoute.keepEngine;
  return BackgroundAudioRoute.handOffToService;
}

/// شريط الأدوات: بيتخفي لوحده بعد ٣ ثواني من آخر لمسة، ويفضل ظاهر لو
/// المستخدم قافله (lock) أو الفيديو واقف.
const Duration playerOverlayIdle = Duration(seconds: 3);

bool overlayVisible({
  required bool visible,
  required bool locked,
  required bool playing,
  required Duration sinceInteraction,
}) {
  if (locked) return false;
  if (!playing) return true;
  if (!visible) return false;
  return sinceInteraction < playerOverlayIdle;
}

/// وضع ملء الشاشة: ملء (بعرض الشاشة)، احتواء (كامل)، تقريب.
enum VideoFit { contain, cover, fill, moderate }

VideoFit nextFit(VideoFit fit) => switch (fit) {
      VideoFit.moderate => VideoFit.contain,
      VideoFit.contain => VideoFit.cover,
      VideoFit.cover => VideoFit.fill,
      VideoFit.fill => VideoFit.moderate,
    };

String fitLabel(VideoFit fit) => switch (fit) {
      VideoFit.moderate => 'معتدل',
      VideoFit.contain => 'احتواء',
      VideoFit.cover => 'ملء',
      VideoFit.fill => 'تقريب',
    };

/// تكبير «معتدل» فوق الاحتواء: ١.٢٥ يعني الصورة أكبر بربع وعشرين في المية
/// من الاحتواء، وبيتقص من الجناب شريط ضيق بدل الأشرطة الكبيرة.
const double moderateZoom = 1.25;
