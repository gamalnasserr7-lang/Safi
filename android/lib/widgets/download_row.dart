import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// صف واحد في شاشة التنزيلات.
///
/// أربع حالات: شغّال (زرار إلغاء كبير)، تم، فشل (كارت أكبر بأيقونة خطأ ونص
/// السبب كامل)، وملغي. وفي كل حالة فيه زرار واحد واضح: إلغاء أو حذف.
class DownloadRow extends StatelessWidget {
  const DownloadRow({super.key, required this.item, this.onCancel, this.onRemove});

  final DownloadItem item;
  final VoidCallback? onCancel;
  final VoidCallback? onRemove;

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
          if (failed) ...[
            const SizedBox(height: 10),
            _errorBox(),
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
      DownloadPhase.running => ('تنزيل', SafiColors.gold),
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

  /// نص الخطأ كما هو مفيد للمستخدم: آخر سطر فيه ERROR من stderr، مش أول سطر
  /// (yt-dlp بيكتب تحذيرات كتير قبل الخطأ الحقيقي).
  Widget _errorBox() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: const Color(0x1FF87171),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x40F87171)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 17, color: SafiColors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'سبب التوقف',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFFFCA5A5)),
                ),
                const SizedBox(height: 3),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    readableError(item.message),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.left,
                    style: const TextStyle(fontSize: 11.5, height: 1.55, color: Color(0xFFFCA5A5)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions({required bool failed, required bool active}) {
    if (active) {
      return _RowButton(
        icon: Icons.stop_circle_outlined,
        label: 'إلغاء التنزيل',
        color: SafiColors.gold,
        onTap: onCancel,
      );
    }
    return _RowButton(
      icon: Icons.delete_outline,
      label: failed ? 'حذف من القائمة' : 'حذف',
      color: failed ? SafiColors.red : SafiColors.muted,
      onTap: onRemove,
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
        return 'التنزيل وقف، والملف ما اتحفظش.';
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
