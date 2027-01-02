import 'package:material_ui/material_ui.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// شيت اختيار عناصر playlist أو قناة.
///
/// بيرجّع العناصر المختارة لما المستخدم يدوس «تنزيل»، وبعدها صفحة التنزيل
/// الجماعي هي اللي بتحدد جودة واحدة للكل وتبدأ العناصر مع بعض.
Future<void> showPlaylistSheet({
  required BuildContext context,
  required PlaylistInfo playlist,
  required ValueChanged<List<PlaylistItem>> onNext,
}) {
  final selected = <int>{for (var i = 0; i < playlist.items.length; i++) i};

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    // فتح وقفل أسرع من الافتراضي، عشان الإحساس يبقى فوري.
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 200),
      reverseDuration: Duration(milliseconds: 150),
    ),
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final allSelected = selected.length == playlist.items.length;
          return Container(
            decoration: const BoxDecoration(
              color: Color(0xF7141615),
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              border: Border(top: BorderSide(color: Color(0xFF2E3034))),
            ),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.86,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 8),
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF3A3D42),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  playlist.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${playlist.items.length} عنصر · ${formatDuration(playlist.totalSeconds)}',
                                  style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(sheetContext).pop(),
                            icon: const Icon(Icons.close, size: 16, color: SafiColors.muted),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'اختار ${selected.length} من ${playlist.items.length}',
                              style: const TextStyle(fontSize: 11, color: SafiColors.muted),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => setSheetState(() {
                              if (allSelected) {
                                selected.clear();
                              } else {
                                selected
                                  ..clear()
                                  ..addAll(List<int>.generate(playlist.items.length, (i) => i));
                              }
                            }),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: Icon(
                              allSelected ? Icons.check_box : Icons.check_box_outline_blank,
                              size: 16,
                              color: SafiColors.gold,
                            ),
                            label: Text(
                              allSelected ? 'إلغاء الكل' : 'تحديد الكل',
                              style: const TextStyle(fontSize: 11.5, color: SafiColors.gold),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: SafiColors.line),
                    Flexible(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                        itemCount: playlist.items.length,
                        itemBuilder: (context, index) {
                          final item = playlist.items[index];
                          final isSelected = selected.contains(index);
                          return InkWell(
                            onTap: () => setSheetState(() {
                              if (isSelected) {
                                selected.remove(index);
                              } else {
                                selected.add(index);
                              }
                            }),
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                                    size: 18,
                                    color: isSelected ? SafiColors.gold : SafiColors.muted,
                                  ),
                                  const SizedBox(width: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: SizedBox(
                                      width: 56,
                                      height: 34,
                                      child: item.thumbnailUrl.isEmpty
                                          ? Container(color: const Color(0xFF23262B))
                                          : Image.network(
                                              item.thumbnailUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (context, error, stack) =>
                                                  Container(color: const Color(0xFF23262B)),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.durationSeconds == null
                                              ? '-'
                                              : formatDuration(item.durationSeconds!),
                                          style: const TextStyle(fontSize: 10, color: SafiColors.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const Divider(height: 1, color: SafiColors.line),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                      child: FilledButton.icon(
                        onPressed: selected.isEmpty
                            ? null
                            : () {
                                final chosen = [
                                  for (var i = 0; i < playlist.items.length; i++)
                                    if (selected.contains(i)) playlist.items[i],
                                ];
                                Navigator.of(sheetContext).pop();
                                onNext(chosen);
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: SafiColors.gold,
                          foregroundColor: const Color(0xFF161616),
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                          selected.isEmpty
                              ? 'اختار عنصر واحد على الأقل'
                              : 'تنزيل · ${selected.length}',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
