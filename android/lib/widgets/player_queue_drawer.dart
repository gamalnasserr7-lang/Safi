/// درج القايمة جوّه المشغّل: قايمة اللي بيتشغّل (قايمة تنزيل أو طابور)،
/// واللي شغّال دلوقتي معلام، والدوسة على أي صف بتشغّله.
library;

import 'package:material_ui/material_ui.dart';

import '../services/player_logic.dart';
import '../theme/app_theme.dart';

/// عنصر واحد في قايمة المشغّل.
class PlayerQueueItem {
  const PlayerQueueItem({
    required this.title,
    required this.url,
    this.isLocal = false,
    this.quality = '',
  });

  final String title;
  final String url;
  final bool isLocal;
  final String quality;
}

class PlayerQueueDrawer extends StatelessWidget {
  const PlayerQueueDrawer({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onPick,
    this.onClose,
  });

  final List<PlayerQueueItem> items;
  final int currentIndex;
  final ValueChanged<int> onPick;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 260,
        height: double.infinity,
        color: const Color(0xF21A1B1E),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'القايمة',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: SafiColors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey<String>('player-queue-close'),
                      onPressed: onClose,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: SafiColors.muted,
                      ),
                      tooltip: 'اقفل القايمة',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  key: const ValueKey<String>('player-queue-list'),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final current = index == currentIndex;
                    return InkWell(
                      key: ValueKey<String>('player-queue-item-$index'),
                      onTap: () => onPick(index),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: current
                              ? SafiColors.gold.withValues(alpha: 0.12)
                              : Colors.transparent,
                          border: Border(
                            bottom: BorderSide(
                              color: SafiColors.line.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              current
                                  ? Icons.equalizer_rounded
                                  : Icons.play_arrow_rounded,
                              size: 15,
                              color: current ? SafiColors.gold : SafiColors.muted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight:
                                      current ? FontWeight.w800 : FontWeight.w600,
                                  color: current
                                      ? SafiColors.gold
                                      : SafiColors.text,
                                ),
                              ),
                            ),
                            if (item.isLocal)
                              const Icon(
                                Icons.offline_pin_outlined,
                                size: 13,
                                color: SafiColors.muted,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// عنوان سطر الدرج: «3 من 12» — بيقول للمستخدم هو فين في القايمة.
String queuePositionLabel(int index, int length) {
  if (length <= 0) return '';
  return '${index + 1} من $length';
}

/// التالي/السابق في القايمة: نفس قاعدة `stepTrack` بالحرف، عشان الدرج
/// والأزرار ما يختلفوش.
int? queueStep({
  required int index,
  required int delta,
  required int length,
  required bool repeatAll,
}) => stepTrack(index, delta, length, repeatAll: repeatAll);
