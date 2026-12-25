import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

class MediaCard extends StatelessWidget {
  const MediaCard({super.key, required this.media, required this.onChooseQuality, required this.onOpenDownloads});

  final MediaInfo media;
  final VoidCallback onChooseQuality;
  final VoidCallback onOpenDownloads;

  @override
  Widget build(BuildContext context) {
    final videoCount = media.formats.where((f) => f.kind == FormatKind.video).length;
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      decoration: BoxDecoration(
        color: const Color(0xF017181A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SafiColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 118,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  media.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: SafiColors.text),
                ),
                const SizedBox(height: 3),
                Text(
                  [media.source, '$videoCount جودات'].where((part) => part.isNotEmpty).join(' · '),
                  style: const TextStyle(fontSize: 11, color: SafiColors.muted),
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onChooseQuality,
                        style: FilledButton.styleFrom(
                          backgroundColor: SafiColors.gold,
                          foregroundColor: const Color(0xFF161616),
                          minimumSize: const Size.fromHeight(40),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        icon: const Icon(Icons.file_download_outlined, size: 17),
                        label: const Text('اختر الجودة'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onOpenDownloads,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: SafiColors.text,
                          backgroundColor: SafiColors.surfaceAlt,
                          side: const BorderSide(color: SafiColors.line),
                          minimumSize: const Size.fromHeight(40),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        child: const Text('التنزيلات'),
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
