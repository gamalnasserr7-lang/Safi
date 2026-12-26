import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';

Future<void> showFormatSheet({
  required BuildContext context,
  required MediaInfo media,
  required String folder,
  required SaveFolders folders,
  required ValueChanged<FormatOption> onStart,
  bool preferAudio = false,
}) {
  final audio = media.formats.where((f) => f.kind == FormatKind.audio).toList();
  final video = media.formats.where((f) => f.kind == FormatKind.video).toList();
  // تبويب «الموسيقى» بيفتح الشيت على الصوت جاهز، بدل ما يفتح على الفيديو.
  FormatOption? selected = preferAudio && audio.isNotEmpty
      ? audio.first
      : video.isNotEmpty
          ? video.first
          : (audio.isNotEmpty ? audio.first : null);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            decoration: const BoxDecoration(
              color: Color(0xF7141615),
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              border: Border(top: BorderSide(color: Color(0xFF2E3034))),
            ),
            child: SafeArea(
              top: false,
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
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 64,
                          height: 40,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: const RadialGradient(
                              center: Alignment(-0.6, -0.6),
                              radius: 1.3,
                              colors: [Color(0xFF2B3A5C), Color(0xFF101521)],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                media.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [formatDuration(media.durationSeconds), media.source].where((p) => p.isNotEmpty).join(' · '),
                                style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close, size: 16, color: SafiColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: SafiColors.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('تنزيل بصيغة', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        Text(
                          '${shortenFolder(folders.video)} · ${shortenFolder(folders.audio)}',
                          style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
                        ),
                      ],
                    ),
                  ),
                  if (audio.isNotEmpty) ...[
                    const _SectionLabel(text: 'صوت'),
                    _TileGrid(
                      options: audio,
                      selected: selected,
                      onTap: (option) => setSheetState(() => selected = option),
                    ),
                  ],
                  if (video.isNotEmpty) ...[
                    const _SectionLabel(text: 'فيديو · MP4'),
                    _TileGrid(
                      options: video,
                      selected: selected,
                      onTap: (option) => setSheetState(() => selected = option),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: selected == null
                                ? null
                                : () {
                                    final option = selected!;
                                    Navigator.of(context).pop();
                                    onStart(option);
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: SafiColors.gold,
                              foregroundColor: const Color(0xFF161616),
                              minimumSize: const Size.fromHeight(46),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                            ),
                            icon: const Icon(Icons.file_download_outlined, size: 18),
                            label: Text(
                              selected == null
                                  ? 'تنزيل'
                                  : 'تنزيل · ${selected!.sizeBytes == null ? selected!.label : formatBytes(selected!.sizeBytes)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(text, style: const TextStyle(fontSize: 11, color: SafiColors.muted)),
      ),
    );
  }
}

class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.options, required this.selected, required this.onTap});

  final List<FormatOption> options;
  final FormatOption? selected;
  final ValueChanged<FormatOption> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.05,
        children: [
          for (final option in options)
            InkWell(
              onTap: () => onTap(option),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                decoration: BoxDecoration(
                  color: option.id == selected?.id ? SafiColors.goldDim : const Color(0xFF191A1D),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: option.id == selected?.id ? SafiColors.gold : SafiColors.line,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      option.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: option.id == selected?.id ? SafiColors.gold : SafiColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      option.sizeBytes != null ? formatBytes(option.sizeBytes) : option.sub,
                      style: const TextStyle(fontSize: 9.5, color: SafiColors.muted),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
