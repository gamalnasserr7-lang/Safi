/// مسارات ملفات التطبيق بعد ما اتلمّت في مجلد واحد.
///
/// التطبيق كان بيحفظ الفيديو في `Movies/Safi`، والصوت في `Music/Safi`،
/// والترجمات في `Download/...`. المستخدم طلب مجلد واحد منظّم اسمه «صافي»،
/// فبقت الملفات تتحفظ في `Safi/فيديو` و`Safi/صوت` و`Safi/ترجمات`.
///
/// الملفات القديمة بتتنقل في أندرويد عن طريق MediaStore (مش نقل ملفات)،
/// واللي بيرجّع خريطة المسار القديم ← الجديد. الدالة دي بتطبّق الخريطة على
/// المسارات المحفوظة في السجل، عشان صف نزّل قبل التغيير ما يبقاش «مفقود».
library;

/// جذر مجلد التطبيق في التخزين المشترك.
const String safiRootDir = 'Safi';
const String safiVideoDir = '$safiRootDir/فيديو';
const String safiAudioDir = '$safiRootDir/صوت';
const String safiTextDir = '$safiRootDir/ترجمات';

/// المجلدات اللي كانت مستخدمة قبل التوحيد، بالترتيب.
const List<String> safiLegacyDirs = <String>[
  'Movies/Safi',
  'Music/Safi',
  'Download/مجلد الترجمات',
  'Download/Safi',
  'Documents/Safi/الترجمات',
];

/// المسار الجديد لمسار قديم، أو نفس المسار لو مش من مجلدات النسخ القديمة.
String migrateSafiPath(String path) {
  if (path.isEmpty) return path;
  for (final legacy in safiLegacyDirs) {
    final marker = '/$legacy/';
    final at = path.indexOf(marker);
    if (at < 0) continue;
    final rest = path.substring(at + marker.length);
    return '${path.substring(0, at)}/${_targetFor(legacy)}/$rest';
  }
  return path;
}

String _targetFor(String legacy) {
  if (legacy.startsWith('Movies')) return safiVideoDir;
  if (legacy.startsWith('Music')) return safiAudioDir;
  return safiTextDir;
}

/// بيطبّق خريطة النقل اللي رجعت من أندرويد على المسار المحفوظ.
///
/// المطابقة على المسار الكامل أولًا (أدق حاجة: الملف ده بعينه اتنقل)،
/// وبعدها على المجلد (لو الخريطة جت من غير اسم).
String applyMovedPath(String path, Map<String, String> moved) {
  if (path.isEmpty) return path;
  final exact = moved[path];
  if (exact != null) return exact;
  return migrateSafiPath(path);
}
