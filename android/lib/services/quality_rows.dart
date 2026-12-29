import '../models/models.dart';

/// الجودات المعروفة اللي بتتعرض في تاب الفيديو.
///
/// قبل كده كان التاب بيعرض كل صف رجع من InnerTube: عشرين صف، نفس الجودة
/// مرتين (WEBM وMP4)، والقايمة أطول من الشاشة. صاحب التطبيق طلب أربع
/// جودات معروفة بالكتير.
const List<int> standardVideoHeights = <int>[1080, 720, 480, 360];

/// أقصى عدد صفوف في تاب الفيديو.
const int maxVideoRows = 4;

/// صفوف تاب الفيديو: جودة واحدة لكل ارتفاع، وأربع صفوف بالكتير.
///
/// القواعد:
/// - صف واحد لكل ارتفاع. لو نفس الارتفاع جاي بصيغتين، بنختار اللي فيه صوت
///   (بيتشغّل على طول من غير تنزيل)، وبعده MP4 على WEBM (أوسع دعم على
///   الأجهزة)، وبعده الأكبر حجمًا.
/// - بنعرض الارتفاعات المعروفة (1080/720/480/360) اللي موجودة، بالترتيب.
/// - لو مفيش ولا واحد منهم، بنعرض أعلى الارتفاعات الموجودة لحد أربعة، عشان
///   التاب مايفضلش فاضي.
/// - الصفوف بتحتفظ بنصها زي ما هو (الصيغة).
List<FormatOption> topVideoRows(List<FormatOption> formats, {int max = maxVideoRows}) {
  final video = formats.where((option) => option.kind == FormatKind.video).toList();
  if (video.isEmpty) return const <FormatOption>[];

  final byHeight = <int, FormatOption>{};
  for (final option in video) {
    final height = option.height ?? 0;
    final current = byHeight[height];
    if (current == null || _preferred(option, current)) byHeight[height] = option;
  }

  final picked = <FormatOption>[];
  for (final height in standardVideoHeights) {
    final row = byHeight[height];
    if (row != null) picked.add(row);
  }
  if (picked.isEmpty) {
    final heights = byHeight.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final height in heights) {
      if (picked.length >= max) break;
      picked.add(byHeight[height]!);
    }
  }
  return picked.length > max ? picked.sublist(0, max) : picked;
}

/// الصيغة من نص الصف: WEBM لو مكتوبة، وإلا MP4.
String containerOf(FormatOption option) {
  final sub = option.sub.toUpperCase();
  if (sub.contains('WEBM')) return 'WEBM';
  if (sub.contains('MP4')) return 'MP4';
  return '';
}

bool _preferred(FormatOption candidate, FormatOption current) {
  if (candidate.hasAudio != current.hasAudio) return candidate.hasAudio;
  final candidateMp4 = containerOf(candidate) == 'MP4';
  final currentMp4 = containerOf(current) == 'MP4';
  if (candidateMp4 != currentMp4) return candidateMp4;
  return (candidate.sizeBytes ?? 0) > (current.sizeBytes ?? 0);
}
