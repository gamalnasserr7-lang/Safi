/// رسالة عربية لكل كود فشل من استخراج الصوت.
///
/// الكوتلن بيرجّع كود (`no_audio_stream`، `timeout`، `publish_failed`…) لأن
/// التقرير محتاج الكود، والمستخدم محتاج جملة تقول له يعمل إيه. قبل كده
/// الواجهة كانت بتكتب «تعذّر تحويل الصوت: ffmpeg_failed» — كود مش سبب.
String audioExportMessage(String code, String detail) {
  switch (code.trim().toLowerCase()) {
    case 'missing_path':
      return 'مش لاقي الفيديو على الجهاز.';
    case 'video_missing':
      return 'ملف الفيديو مش موجود على الجهاز. نزّله تاني وجرّب.';
    case 'no_audio_stream':
      return 'الفيديو ده مافيهوش صوت أصلًا.';
    case 'no_ffmpeg':
      return 'مش قادر أحوّل الملف على الجهاز ده. جرّب تاني.';
    case 'timeout':
      return 'التحويل خد وقت أطول من المتوقع. جرّب فيديو أقصر، أو سيب الشاشة مفتوحة.';
    case 'ffmpeg_failed':
      return 'التحويل ماقدرش يخلص. جرّب تاني.';
    case 'publish_failed':
      return 'الصوت اتحوّل بس مش قادر أحفظه في مجلد الموسيقى. جرّب تاني، ولو كرر شوف مساحة الجهاز.';
    case 'workdir_failed':
      return 'مش قادر أجهّز مساحة مؤقتة للتحويل. شوف مساحة الجهاز وجرّب تاني.';
    case 'item_busy':
      return 'فيه عملية شغالة على الملف ده دلوقتي. استنى تخلص وجرّب تاني.';
    default:
      return 'تعذّر تحويل الصوت. جرّب تاني.';
  }
}
