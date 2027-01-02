import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';

/// شيت الأفعال اللي بيفتح من الثلاث نقط في صف التنزيلات.
///
/// الترتيب والأيقونات زي الصورة اللي المستخدم بعتها بالظبط: هيدر فيه صورة
/// الفيديو وعنوانه ومصدره، وبعده أربع سطور — التعديل في الخزنة، تحويل إلى
/// صوت، مشاركة، حذف من الجهاز.
class DownloadActionsSheet extends StatelessWidget {
  const DownloadActionsSheet({
    super.key,
    required this.item,
    this.onVault,
    this.onConvertAudio,
    this.onShare,
    this.onDelete,
    this.onExportPdf,
    this.onTranscript,
    this.onSubtitle,
  });

  final DownloadItem item;
  final VoidCallback? onVault;
  final VoidCallback? onConvertAudio;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;

  /// تحويل الفيديو لملف مذاكرة PDF. بيظهر بس لما يكون فيه ترجمة محفوظة.
  final VoidCallback? onExportPdf;

  /// الأفعال اللي كانت في القايمة القديمة: النص والترجمة، المجلد، وجلب
  /// ترجمة. مكانها هنا بعد سطور الصورة، عشان ماتضيعش من غير بديل.
  final VoidCallback? onTranscript;
  final VoidCallback? onSubtitle;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      // الشيت بيسكرول: على شاشة قصيرة أو بخط كبير، سطور الأفعال أكتر من
      // المساحة، ومكانش ينفع يفيض برّا الشاشة.
      child: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(height: 10),
          // مقبض صغير: الشيت بيتقفل بالسحب زي أي شيت تاني.
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: SafiColors.edge,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            child: Row(
              children: <Widget>[
                _HeaderThumb(item: item),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: SafiColors.text,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sourceHost(item.url),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SafiText.meta.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: SafiColors.edge),
          _ActionRow(
            icon: Icons.lock_outline_rounded,
            label: 'التعديل في الخزنة',
            onTap: onVault,
          ),
          _ActionRow(
            icon: Icons.music_note_rounded,
            label: 'تحويل إلى صوت',
            onTap: onConvertAudio,
          ),
          _ActionRow(
            icon: Icons.share_outlined,
            label: 'مشاركة',
            onTap: onShare,
          ),
          _ActionRow(
            icon: Icons.delete_outline_rounded,
            label: 'حذف من الجهاز',
            onTap: onDelete,
            danger: true,
          ),
          // خيار الـPDF: بيظهر بس لما يكون فيه ترجمة محفوظة، لأن الملف
          // بيتعمل من الترجمة نفسها.
          if (onExportPdf != null)
            _ActionRow(
              icon: Icons.picture_as_pdf_outlined,
              label: 'ملف مذاكرة PDF',
              onTap: onExportPdf,
            ),
          if (onTranscript != null)
            _ActionRow(
              icon: Icons.notes_rounded,
              label: 'النص والترجمة',
              onTap: onTranscript,
            ),
          if (onSubtitle != null)
            _ActionRow(
              icon: Icons.subtitles_outlined,
              label: 'ترجمة',
              // سطر واحد تحت الاسم: الصف لوحده مكانش بيقول بيعمل إيه.
              // الشيت قابل للسكرول، والسطر بيلف على أكتر من سطر لو النص
              // كبير بدل ما يتقص.
              note: 'بتنزّل ترجمة للفيديو اللي نزّلته من غيرها',
              onTap: onSubtitle,
            ),
          const SizedBox(height: 8),
        ],
        ),
      ),
    );
  }
}

/// صورة الفيديو في الهيدر: الملف المحلي الأول، وبعده الرابط، وبعده أيقونة.
class _HeaderThumb extends StatelessWidget {
  const _HeaderThumb({required this.item});

  final DownloadItem item;

  @override
  Widget build(BuildContext context) {
    final local = (item.thumbPath ?? '').trim();
    final remote = (item.thumbnailUrl ?? '').trim();
    final placeholder = Icon(
      item.isAudio ? Icons.graphic_eq_rounded : Icons.movie_outlined,
      size: 20,
      color: SafiColors.muted,
    );
    Widget? picture;
    if (!item.isAudio) {
      if (local.isNotEmpty && File(local).existsSync()) {
        picture = Image.file(
          File(local),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => placeholder,
        );
      } else if (remote.isNotEmpty) {
        picture = Image.network(
          remote,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => placeholder,
        );
      }
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Container(
        width: 58,
        height: 58,
        color: Colors.white.withValues(alpha: 0.05),
        alignment: Alignment.center,
        child: picture ?? placeholder,
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.note,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  /// سطر صغير تحت الاسم: شرح مختصر للفعل. اختياري.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final color = danger ? SafiColors.red : SafiColors.text;
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              Navigator.of(context).pop();
              onTap!();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 19, color: danger ? SafiColors.red : SafiColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (note != null && note!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      note!,
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.4,
                        color: SafiColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// سطر المصدر تحت العنوان: اسم الموقع بس، من غير المسار ولا الاستعلام.
String sourceHost(String? url) {
  final raw = (url ?? '').trim();
  if (raw.isEmpty) return '';
  final parsed = Uri.tryParse(raw);
  final host = parsed?.host ?? '';
  if (host.isEmpty) return raw;
  return host.startsWith('www.') ? host.substring(4) : host;
}
