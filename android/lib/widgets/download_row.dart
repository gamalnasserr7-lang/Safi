import 'package:flutter/material.dart';

import '../build_flags.dart';
import '../format_utils.dart';
import '../models/models.dart';
import '../services/error_mapper.dart';
import '../theme/app_theme.dart';

/// صف واحد في شاشة التنزيلات.
///
/// أربع حالات: شغّال (زرار إلغاء كبير)، تم، فشل (كارت أكبر بأيقونة خطأ ونص
/// السبب كامل)، وملغي. وفي كل حالة فيه زرار واحد واضح: إلغاء أو حذف.
class DownloadRow extends StatelessWidget {
  const DownloadRow({
    super.key,
    required this.item,
    this.onCancel,
    this.onRemove,
    this.onRetry,
    this.onOpen,
    this.onShare,
    this.onOpenFolder,
    this.onPause,
    this.onResume,
    this.onMoveUp,
    this.onMoveDown,
  });

  final DownloadItem item;
  final VoidCallback? onCancel;
  final VoidCallback? onRemove;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;
  final VoidCallback? onShare;
  final VoidCallback? onOpenFolder;

  /// إيقاف مؤقت وتكميل. بيظهروا للشغّال والمتوقف بالترتيب.
  final VoidCallback? onPause;
  final VoidCallback? onResume;

  /// تحريك العنصر في الطابور. بيظهر بس للعناصر اللي في الانتظار.
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context) {
    final phase = item.phase;
    final failed = phase == DownloadPhase.failed;
    final active = phase == DownloadPhase.running;

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      padding: EdgeInsets.all(failed ? 13 : 10),
      decoration: BoxDecoration(
        color: failed ? const Color(0xF0201416) : const Color(0xF017181A),
        borderRadius: BorderRadius.circular(failed ? 16 : 14),
        border: Border.all(
          color: failed
              ? const Color(0x80F87171)
              : active
                  ? const Color(0x4DFFC61A)
                  : SafiColors.line,
          width: failed ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumb(item: item, failed: failed),
              const SizedBox(width: 10),
              Expanded(child: _headline(failed: failed, active: active)),
            ],
          ),
          if (failed && SafiBuild.developerTools) ...[
            // النص التفصيلي للمطوّر بس. المستخدم العادي بيشوف إن التنزيل فشل
            // وزرارين: إعادة المحاولة وحذف.
            const SizedBox(height: 10),
            _errorBox(context),
          ] else if (phase == DownloadPhase.done) ...[
            const SizedBox(height: 8),
            _bar(SafiColors.green, 1),
          ] else if (active) ...[
            const SizedBox(height: 8),
            _bar(SafiColors.gold, item.percent / 100),
          ],
          const SizedBox(height: 8),
          _actions(failed: failed, active: active),
        ],
      ),
    );
  }

  Widget _headline({required bool failed, required bool active}) {
    final (label, color) = switch (item.phase) {
      DownloadPhase.queued => ('في الانتظار', SafiColors.muted),
      DownloadPhase.running => ('تنزيل', SafiColors.gold),
      DownloadPhase.paused => ('متوقف', SafiColors.gold),
      DownloadPhase.done => ('تم', SafiColors.green),
      DownloadPhase.failed => ('فشل', SafiColors.red),
      DownloadPhase.cancelled => ('ملغي', SafiColors.muted),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                item.title,
                maxLines: failed ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: failed ? 13.5 : 12,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: EdgeInsets.symmetric(horizontal: failed ? 7 : 6, vertical: failed ? 3 : 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: color.withValues(alpha: failed ? 0.45 : 0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (failed) ...[
                    const Icon(Icons.error_outline, size: 12, color: SafiColors.red),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: failed ? 10 : 9,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_subtitle().isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            _subtitle(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: failed ? 10.5 : 10,
              color: active ? SafiColors.muted : (failed ? const Color(0xFFE8A0A0) : SafiColors.muted),
            ),
          ),
        ],
      ],
    );
  }

  Widget _bar(Color color, double value) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: 4,
        backgroundColor: const Color(0xFF26282C),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }

  /// سبب التوقف: جملة عربية قصيرة وخطوة عملية، والنص الإنجليزي مخبّى تحت
  /// «تفاصيل». وفي زرار ينسخ تقرير الخطأ (الإصدار والجهاز والخطأ بس).
  Widget _errorBox(BuildContext context) {
    final info = ErrorMapper.describe(item.message);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 6),
      decoration: BoxDecoration(
        color: const Color(0x1FF87171),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x40F87171)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 17, color: SafiColors.red),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFCA5A5),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      info.message,
                      style: const TextStyle(fontSize: 11, height: 1.55, color: Color(0xFFFCA5A5)),
                    ),
                    if (info.action != null) ...[
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.lightbulb_outline, size: 13, color: SafiColors.gold),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              info.action!,
                              style: const TextStyle(fontSize: 10.5, height: 1.5, color: SafiColors.gold),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (SafiBuild.developerTools && info.raw.isNotEmpty)
            // ExpansionTile بيبني ListTile، والـListTile لازم يكون جوّه Material
            // وإلا إشعار الرش (ink) بيتحسب مش ظاهر وFlutter بيشتكي في وضع
            // التطوير.
            Material(
              color: Colors.transparent,
              child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.only(left: 4, right: 22),
                childrenPadding: const EdgeInsets.only(bottom: 6, right: 4, left: 4),
                iconColor: const Color(0xFFFCA5A5),
                collapsedIconColor: const Color(0xFFFCA5A5),
                dense: true,
                title: const Text(
                  'تفاصيل',
                  style: TextStyle(fontSize: 10.5, color: Color(0xFFFCA5A5)),
                ),
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      info.raw,
                      textAlign: TextAlign.left,
                      style: const TextStyle(fontSize: 10, height: 1.5, color: Color(0xFFE8A0A0)),
                    ),
                  ),
                ],
              ),
              ),
            ),
          if (SafiBuild.developerTools)
            Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _copyReport(context, info),
              icon: const Icon(Icons.copy_all, size: 14, color: Color(0xFFFCA5A5)),
              label: const Text(
                'نسخ تقرير الخطأ',
                style: TextStyle(fontSize: 10.5, color: Color(0xFFFCA5A5)),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyReport(BuildContext context, ErrorInfo info) async {
    await ErrorReport.copy(info);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('اتنسخ تقرير الخطأ. الصقه في أي مكان.', style: TextStyle(fontSize: 12.5)),
          backgroundColor: Color(0xFF1B1C1F),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Widget _actions({required bool failed, required bool active}) {
    if (active) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RowButton(
            icon: Icons.pause_circle_outline,
            label: 'إيقاف مؤقت',
            color: SafiColors.gold,
            onTap: onPause,
          ),
          const SizedBox(height: 6),
          _RowButton(
            icon: Icons.stop_circle_outlined,
            label: 'إلغاء التنزيل',
            color: SafiColors.muted,
            onTap: onCancel,
          ),
        ],
      );
    }
    if (item.isPaused) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RowButton(
            icon: Icons.play_arrow,
            label: 'استكمال',
            color: SafiColors.gold,
            onTap: onResume,
          ),
          const SizedBox(height: 6),
          _RowButton(
            icon: Icons.delete_outline,
            label: 'حذف من القائمة',
            color: SafiColors.muted,
            onTap: onRemove,
          ),
        ],
      );
    }
    if (item.isQueued) {
      return Row(
        children: [
          Expanded(
            child: _CompactButton(
              icon: Icons.arrow_upward,
              label: 'قدّم',
              color: SafiColors.gold,
              onTap: onMoveUp,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _CompactButton(
              icon: Icons.arrow_downward,
              label: 'أخّر',
              color: SafiColors.muted,
              onTap: onMoveDown,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _CompactButton(
              icon: Icons.delete_outline,
              label: 'حذف',
              color: SafiColors.muted,
              onTap: onRemove,
            ),
          ),
        ],
      );
    }
    if (failed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RowButton(
            icon: Icons.refresh,
            label: 'إعادة المحاولة',
            color: SafiColors.gold,
            onTap: onRetry,
          ),
          const SizedBox(height: 6),
          _RowButton(
            icon: Icons.delete_outline,
            label: 'حذف من القائمة',
            color: SafiColors.red,
            onTap: onRemove,
          ),
        ],
      );
    }
    if (item.phase == DownloadPhase.done) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _CompactButton(
                  icon: Icons.play_arrow,
                  label: 'فتح',
                  color: SafiColors.gold,
                  onTap: onOpen,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _CompactButton(
                  icon: Icons.ios_share,
                  label: 'مشاركة',
                  color: SafiColors.muted,
                  onTap: onShare,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _CompactButton(
                  icon: Icons.folder_open,
                  label: 'المجلد',
                  color: SafiColors.muted,
                  onTap: onOpenFolder,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _CompactButton(
            icon: Icons.delete_outline,
            label: 'حذف من القائمة',
            color: SafiColors.muted,
            onTap: onRemove,
          ),
        ],
      );
    }
    return _RowButton(
      icon: Icons.delete_outline,
      label: 'حذف',
      color: SafiColors.muted,
      onTap: onRemove,
    );
  }

  String _subtitle() {
    switch (item.phase) {
      case DownloadPhase.queued:
        return 'مستني دوره في الطابور.';
      case DownloadPhase.paused:
        return 'متوقف مؤقتًا عند ${item.percent.toStringAsFixed(0)}%، والتكميل بيكمّل من نفس النقطة.';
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
        // سبب الفشل مايتعرضش للمستخدم العادي.
        return SafiBuild.developerTools ? 'التنزيل وقف، والملف ما اتحفظش.' : '';
      case DownloadPhase.cancelled:
        return 'اتلغى، والملف ما اتحفظش.';
    }
  }
}

/// آخر سطر فيه ERROR من رسالة المحرك، من غير تكرار كلمة ERROR، وبحد أقصى
/// ٢٤٠ حرف. لو مفيش ERROR خالص بنعرض آخر سطر.
String readableError(String? message) {
  final raw = (message ?? '').trim();
  if (raw.isEmpty) return 'التنزيل وقف قبل ما يخلص. جرّب تاني.';
  final lines = raw
      .split(RegExp(r'[\r\n]+'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return 'التنزيل وقف قبل ما يخلص. جرّب تاني.';
  final errors = lines.where((line) => line.toUpperCase().contains('ERROR')).toList();
  final picked = errors.isNotEmpty ? errors.last : lines.last;
  final cleaned = picked.replaceFirst(RegExp(r'^ERROR:\s*', caseSensitive: false), '');
  return cleaned.length > 240 ? '${cleaned.substring(0, 240)}…' : cleaned;
}

/// زرار بعرض الكارت: سهل الوصول بإيد واحدة، وواضح إنه الإجراء الوحيد
/// المتاح على العنصر.
class _RowButton extends StatelessWidget {
  const _RowButton({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
  }
}

/// زرار صغير جنب زرارين تانيين، في صف واحد.
class _CompactButton extends StatelessWidget {
  const _CompactButton({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.item, required this.failed});

  final DownloadItem item;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      height: 46,
      child: Stack(
        children: [
          Container(
            width: 78,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: RadialGradient(
                center: const Alignment(-0.6, -0.6),
                radius: 1.3,
                colors: failed
                    ? const [Color(0xFF4A2430), Color(0xFF1A1016)]
                    : const [Color(0xFF2B3A5C), Color(0xFF101521)],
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
          if (failed)
            Positioned(
              top: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: SafiColors.red, shape: BoxShape.circle),
                child: const Icon(Icons.priority_high, size: 11, color: Color(0xFF1A1016)),
              ),
            ),
        ],
      ),
    );
  }
}
