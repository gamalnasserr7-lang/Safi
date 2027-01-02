import 'package:material_ui/material_ui.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/title_clean.dart';
import '../theme/app_theme.dart';

class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.media,
    required this.onChooseQuality,
    required this.onOpenDownloads,
    this.onPlay,
  });

  final MediaInfo media;
  final VoidCallback onChooseQuality;
  final VoidCallback onOpenDownloads;

  /// الدوسة على الصورة أو علامة التشغيل: تشغيل على طول من غير شيت جودة.
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final videoCount = media.formats.where((f) => f.kind == FormatKind.video).length;
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [SafiColors.glassStrong, SafiColors.glass],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(SafiRadius.card),
        border: Border.all(color: SafiColors.edge),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 118,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPlay,
              child: Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(-0.6, -0.6),
                      radius: 1.3,
                      colors: [Color(0xFF2B3A5C), Color(0xFF101521)],
                    ),
                  ),
                ),
                // علامة التشغيل بتظهر بس لما يكون فيه فعل وراها. زرار مايعملش
                // حاجة أسوأ من مفيش زرار.
                if (onPlay != null)
                  Center(
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0x73000000),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0x59FFFFFF)),
                      ),
                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 26),
                    ),
                  ),
                if (media.durationSeconds > 0)
                  Positioned(
                    left: 10,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xBF000000),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        formatDuration(media.durationSeconds),
                        style: const TextStyle(fontSize: 10.5, color: Colors.white),
                      ),
                    ),
                  ),
                if (media.isDemo)
                  Positioned(
                    right: 10,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0x33FFC61A)),
                      ),
                      child: const Text(
                        'بيانات عرض',
                        style: TextStyle(fontSize: 9.5, color: SafiColors.gold),
                      ),
                    ),
                  ),
              ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  displayTitle(media.title),
                  textDirection: directionForTitle(displayTitle(media.title)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: SafiColors.text),
                ),
                const SizedBox(height: 3),
                Text(
                  // اسم المصدر بلغة المستخدم: الرمز الداخلي
                  // (facebook_fast / tiktok_fast) مايبانش في الواجهة أبدًا.
                  [sourceLabel(media.source), '$videoCount جودات']
                      .where((part) => part.isNotEmpty)
                      .join(' · '),
                  style: const TextStyle(fontSize: 11, color: SafiColors.muted),
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: _CardButton(
                        icon: Icons.file_download_outlined,
                        label: 'اختر الجودة',
                        onTap: onChooseQuality,
                        filled: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CardButton(
                        icon: Icons.download_rounded,
                        label: 'التنزيلات',
                        onTap: onOpenDownloads,
                        filled: false,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// زرار الكارت: نسخة أساسية ذهبية ونسخة زجاجية جنبها.
class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.filled,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final color = filled ? const Color(0xFF14100A) : SafiColors.text;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? SafiColors.gold : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(SafiRadius.small),
          border: filled ? null : Border.all(color: SafiColors.edge),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
          ],
        ),
      ),
    );
  }
}
