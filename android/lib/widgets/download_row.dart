import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

class DownloadRow extends StatelessWidget {
  const DownloadRow({super.key, required this.item, this.onCancel});

  final DownloadItem item;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (item.phase) {
      DownloadPhase.running => ('تنزيل', SafiColors.gold),
      DownloadPhase.done => ('تم', SafiColors.green),
      DownloadPhase.failed => ('فشل', SafiColors.red),
      DownloadPhase.cancelled => ('ملغي', SafiColors.muted),
    };

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xF017181A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SafiColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 78,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: const RadialGradient(
                center: Alignment(-0.6, -0.6),
                radius: 1.3,
                colors: [Color(0xFF2B3A5C), Color(0xFF101521)],
              ),
            ),
            alignment: Alignment.bottomLeft,
            padding: const EdgeInsets.all(3),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xB3000000),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(item.label, style: const TextStyle(fontSize: 8.5, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color)),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  _subtitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: SafiColors.muted),
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: item.percent / 100,
                    minHeight: 4,
                    backgroundColor: const Color(0xFF26282C),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      item.phase == DownloadPhase.done
                          ? SafiColors.green
                          : item.phase == DownloadPhase.failed
                              ? SafiColors.red
                              : SafiColors.gold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (item.isActive)
            IconButton(
              onPressed: onCancel,
              icon: const Icon(Icons.close, size: 16, color: SafiColors.muted),
              tooltip: 'إلغاء',
            ),
        ],
      ),
    );
  }

  String _subtitle() {
    switch (item.phase) {
      case DownloadPhase.running:
        final parts = <String>[
          '${item.percent.toStringAsFixed(0)}%',
          formatSpeed(item.speedBytesPerSecond),
          formatEta(item.etaSeconds),
        ];
        if (item.isDemo) parts.add('عرض');
        return parts.join(' · ');
      case DownloadPhase.done:
        return 'محفوظ في مجلد صافي';
      case DownloadPhase.failed:
        return item.message ?? 'فشل التنزيل';
      case DownloadPhase.cancelled:
        return 'اتلغى';
    }
  }
}
