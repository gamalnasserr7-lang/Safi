/// توكن إلغاء واحد بيتنقل مع المهمة.
///
/// قبل كده الإلغاء كان Set بمعرّف الصف بيتفحص في مكانين بس (queued و
/// pre-process)، فصف اتلغى وهو بينشر أو بيدمج كان بيكمّل ويعلّم «خلص».
/// التوكن ده بيتبعت لكل حد في المسار، وكل انتقال fallback بيفحصه.
library;

class CancelledException implements Exception {
  const CancelledException();
  @override
  String toString() => 'cancelled';
}

class CancelToken {
  CancelToken();

  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  /// إلغاء مرة واحدة، وبعدها بيفضل ملغي (مفيش رجوع).
  void cancel() {
    _cancelled = true;
  }

  /// بيوقف التنفيذ فورًا لو اتلغى. المسارات اللي بتمسك Exception لازم
  /// تمسك CancelledException الأول وتخرج من غير ما تعتبرها فشل.
  void throwIfCancelled() {
    if (_cancelled) throw const CancelledException();
  }

  /// نفس الفحص بدون استثناء، لمسارات بترجع قيمة بدل ما ترمي.
  bool get cancelled => _cancelled;
}
