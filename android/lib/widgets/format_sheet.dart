import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/download_options.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';

Future<void> showFormatSheet({
  required BuildContext context,
  required MediaInfo media,
  required String folder,
  required SaveFolders folders,
  required void Function(FormatOption option, List<DownloadOption> extras) onStart,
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

  // خيارات إضافية بتتبني في دوال نقية في download_options.dart.
  SubtitleChoice subtitle = SubtitleChoice.none;
  bool embedSubs = false;
  bool extrasOpen = false;
  bool trimOpen = false;
  final fromController = TextEditingController();
  final toController = TextEditingController();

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
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final trimError = trimProblem(
            fromController.text,
            toController.text,
            durationSeconds: media.durationSeconds,
          );
          final fromSeconds = parseMmSs(fromController.text);
          final toSeconds = parseMmSs(toController.text);
          final trimSummary = fromController.text.trim().isEmpty && toController.text.trim().isEmpty
              ? 'الفيديو كله'
              : (trimError == null && fromSeconds != null && toSeconds != null
                  ? '${fromController.text.trim()} → ${toController.text.trim()}'
                  : 'ناقص');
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
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                  const Divider(height: 1, color: SafiColors.line),
                  InkWell(
                    onTap: () => setSheetState(() => extrasOpen = !extrasOpen),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Icon(
                            extrasOpen ? Icons.expand_less : Icons.expand_more,
                            size: 18,
                            color: SafiColors.muted,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text('ترجمة الفيديو',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                          ),
                          Text(
                            subtitle == SubtitleChoice.none
                                ? 'بدون'
                                : subtitle.label + (embedSubs ? ' · مثبّتة' : ''),
                            style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (extrasOpen) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final choice in SubtitleChoice.values)
                            InkWell(
                              onTap: () => setSheetState(() => subtitle = choice),
                              borderRadius: BorderRadius.circular(99),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: subtitle == choice ? SafiColors.goldDim : Colors.transparent,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: subtitle == choice
                                        ? const Color(0x80FFC61A)
                                        : SafiColors.line,
                                  ),
                                ),
                                child: Text(
                                  choice.label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: subtitle == choice ? FontWeight.w800 : FontWeight.w400,
                                    color: subtitle == choice ? SafiColors.gold : SafiColors.muted,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (subtitle != SubtitleChoice.none)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 16, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'ثبّتها جوّه الفيديو بـffmpeg بدل ملف منفصل',
                                style: const TextStyle(fontSize: 10.5, height: 1.5, color: SafiColors.muted),
                              ),
                            ),
                            Switch(
                              value: embedSubs,
                              onChanged: (value) => setSheetState(() => embedSubs = value),
                              activeThumbColor: const Color(0xFF161616),
                              activeTrackColor: SafiColors.gold,
                              inactiveThumbColor: Colors.white,
                              inactiveTrackColor: const Color(0xFF33363B),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const Divider(height: 1, color: SafiColors.line),
                  InkWell(
                    onTap: () => setSheetState(() => trimOpen = !trimOpen),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Icon(
                            trimOpen ? Icons.expand_less : Icons.expand_more,
                            size: 18,
                            color: SafiColors.muted,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text('جزء محدد من الفيديو',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                          ),
                          Text(
                            trimSummary,
                            style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (trimOpen) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: _TimeField(
                              label: 'من',
                              controller: fromController,
                              onChanged: (_) => setSheetState(() {}),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _TimeField(
                              label: 'إلى',
                              controller: toController,
                              onChanged: (_) => setSheetState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text(
                        trimError ?? 'بصيغة mm:ss. سيبهم فاضيين لو عايز الفيديو كله.',
                        style: TextStyle(
                          fontSize: 10.5,
                          height: 1.5,
                          color: trimError == null ? SafiColors.muted : const Color(0xFFFCA5A5),
                        ),
                      ),
                    ),
                  ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: selected == null || trimError != null
                                ? null
                                : () {
                                    final option = selected!;
                                    final extras = <DownloadOption>[
                                      ...subtitleOptions(subtitle, embed: embedSubs),
                                      if (fromSeconds != null &&
                                          toSeconds != null &&
                                          trimError == null)
                                        ...trimOptions(fromSeconds, toSeconds),
                                    ];
                                    Navigator.of(context).pop();
                                    onStart(option, extras);
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: SafiColors.gold,
                              foregroundColor: const Color(0xFF161616),
                              minimumSize: const Size.fromHeight(46),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.file_download_outlined, size: 18),
                            label: Text(
                              selected == null
                                  ? 'تنزيل'
                                  : 'تنزيل · ${selected!.sizeBytes == null ? selected!.label : formatBytes(selected!.sizeBytes)}',
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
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
  ).whenComplete(() {
    fromController.dispose();
    toController.dispose();
  });
}

/// حقل وقت بصيغة mm:ss.
class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: TextInputType.datetime,
      textDirection: TextDirection.ltr,
      style: const TextStyle(fontSize: 12.5, color: SafiColors.text),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        hintText: '00:00',
        labelStyle: const TextStyle(fontSize: 11, color: SafiColors.muted),
        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF5A5F66)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: SafiColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: SafiColors.gold),
        ),
      ),
    );
  }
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
