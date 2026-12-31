/// تحذير المساحة قبل التنزيل.
///
/// الرسالة القديمة («مفيش مساحة») كانت بتظهر بعد الفشل. التحذير ده بيظهر
/// قبل ما التنزيل يبدأ لما المساحة الفاضية ماتكفيش الحجم المتوقع + هامش،
/// والتنزيل بيكمّل لو المستخدم عايز.
library;

/// الهامش فوق الحجم المتوقع: الدمج والتجهيز بيكتبوا ملفين مؤقتين.
const int storageMarginBytes = 200 * 1024 * 1024;

/// رسالة التحذير، أو null لو المساحة كفاية.
String? storageWarning({
  required int? freeBytes,
  required int? expectedBytes,
}) {
  if (freeBytes == null || freeBytes <= 0) return null;
  // الحجم مش معروف: بنسكت بدل ما نخوّف من غير رقم.
  final expected = expectedBytes ?? 0;
  final needed = expected > 0 ? expected + storageMarginBytes : storageMarginBytes;
  if (freeBytes >= needed) return null;
  final freeMb = (freeBytes / (1024 * 1024)).floor();
  return 'المساحة الفاضية $freeMb م.ب بس، والتنزيل محتاج أكتر. امسح حاجة قبل ما تبدأ.';
}
