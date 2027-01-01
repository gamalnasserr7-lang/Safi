import '../models/models.dart';

/// الصفوف اللي ملفاتها مش موجودة على الجهاز.
///
/// السجل بيفضل زي ما هو لحد ما الفحص يخلص: العنصر مايتشالش غير بعد ما الفحص
/// يرجع إن الملف مش موجود فعلًا. مسار فاضي، أو فحص بيرمي استثناء، معناه «مش
/// متأكدين»، والعنصر بيفضل — سجل الخزنة مايتشالش بالغلط.
///
/// الحالة اللي ده بيتحل بيها: استرجاع النسخة على تليفون جديد بيرجّع السجل،
/// وملفات الخزنة مابتترجعش (مستثناة من النسخ الاحتياطي بقرار المستخدم)،
/// فالصفوف بتفضل على الشاشة من غير ملف وراها.
/// بيرجّع الصفوف اللي ملفها مش موجود، من غير ما يشيلها من السجل.
///
/// القرار اتغيّر بعد تقرير ميداني: التنضيف كان بيشيل الصف من التاريخ على
/// طول، وده بيمسح أثر ملف حقيقي لو الفحص غلط (مسار اتغيّر، صلاحية، أو
/// إعادة تسمية من برّه). دلوقتي الصف بيتعلّم «الملف مش موجود» وبيفضل
/// ظاهر، والمستخدم هو اللي يقرر.
Future<List<DownloadItem>> missingVaultItems(
  List<DownloadItem> items, {
  required Future<bool> Function(String path) exists,
}) async {
  final gone = <DownloadItem>[];
  for (final item in items) {
    if (!item.inVault) continue;
    final path = item.savedPath;
    if (path == null || path.trim().isEmpty) continue;
    bool there;
    try {
      there = await exists(path);
    } catch (_) {
      there = true;
    }
    if (!there) gone.add(item);
  }
  return gone;
}
