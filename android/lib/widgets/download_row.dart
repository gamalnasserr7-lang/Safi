import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/error_mapper.dart';
import '../theme/app_theme.dart';

/// صف واحد في شاشة التنزيلات، بأسلوب «زجاج»: كارت شفاف، النسبة كبيرة، شريط
/// رفيع، وزرار واحد أساسي للحالة الحالية بدل أربع أزرار متكدسة.
///
/// الحالات: شغّال، في الانتظار، متوقف، تم، فشل، ملغي. وفي كل حالة فيه إجراء
/// أساسي واحد واضح، وأي إجراء تاني بيبقى زرار صغير جنبه.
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
    this.onDetails,
    this.onSubtitle,
    this.onOpenSubtitle,
    this.onOpenTranscript,
    this.onOpenExternal,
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

  /// فتح شيت التفاصيل: الضغط على اسم الملف بيفتحه.
  final VoidCallback? onDetails;

  /// فتح الملف في مشغّل تاني على الجهاز.
  final VoidCallback? onOpenExternal;

  /// جلب ترجمة لملف نزل خلاص. بيظهر بس لما يكون فيه لغات متاحة ولسه
  /// مفيش ترجمة محفوظة مع الملف.
  final VoidCallback? onSubtitle;

  /// فتح ملف الترجمة اللي نزل مع الفيديو وقراءة نصه.
  final VoidCallback? onOpenSubtitle;

  /// فتح النص الكامل (الترجمة + النص الأصلي) في شاشة قراءة.
  final VoidCallback? onOpenTranscript;

  @override
  Widget build(BuildContext context) {
    final phase = item.phase;
    final failed = phase == DownloadPhase.failed;
    final active = phase == DownloadPhase.running;
    final done = phase == DownloadPhase.done;

    final accent = switch (phase) {
      DownloadPhase.running => SafiColors.gold,
      DownloadPhase.paused => SafiColors.gold,
      DownloadPhase.queued => SafiColors.muted,
      DownloadPhase.done => SafiColors.green,
      DownloadPhase.failed => SafiColors.red,
      DownloadPhase.cancelled => SafiColors.muted,
    };

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: failed
              ? const [Color(0x2AF87171), Color(0x0DF87171)]
              : const [SafiColors.glassStrong, SafiColors.glass],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(SafiRadius.card),
        border: Border.all(
          color: failed
              ? const Color(0x66E0736B)
              : active
              ? SafiColors.gold.withValues(alpha: 0.34)
              : SafiColors.edge,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StateBadge(phase: phase, accent: accent),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: onDetails,
                  behavior: HitTestBehavior.opaque,
                  child: _headline(
                    failed: failed,
                    active: active,
                    accent: accent,
                  ),
                ),
              ),
              if (active) ...[
                const SizedBox(width: 8),
                Text(
                  '${item.percent.toStringAsFixed(0)}%',
                  style: SafiText.percent,
                ),
              ],
            ],
          ),
          // ملف الترجمة اللي نزل مع الفيديو: سطر لوحده بيتقري بالدوس عليه.
          // الصف بيتبني من `subtitlePath` المحفوظ، فبيفضل ظاهر بعد إعادة
          // تشغيل التطبيق — ولو الملف مش موجود بنقول السبب بدل زرار ميت.
          if ((item.subtitlePath ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            _subtitleLine(),
          ],
          if (active || done || item.isPaused) ...[
            const SizedBox(height: 11),
            if (item.merging && item.phase == DownloadPhase.running)
              _indeterminateBar(accent)
            else
              _bar(accent, active || item.isPaused ? item.percent / 100 : 1),
          ],
          // سبب الفشل بيظهر دايمًا، مش في وضع المطوّر بس: المستخدم لازم
          // يعرف ليه وقف بدل ما يشوف «فشل» وبس.
          // الجملة بتظهر بس لو فيه حالة حقيقية تتقال. لو مفيش، الصف بيفضل
          // محايد والسبب الخام في صفحة الأدمن.
          if (failed &&
              (item.friendlyMessage ||
                  ErrorMapper.friendlyTitle(item.message) != null)) ...[
            const SizedBox(height: 10),
            _errorBox(context),
          ],
          // «تم» بس فيه حاجة تتقال (الحرق ماحصلش): سطر هادي، مش صندوق خطأ.
          if (done && (item.message ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            _noteLine(),
          ],
          const SizedBox(height: 11),
          _actions(failed: failed, active: active),
        ],
      ),
    );
  }

  Widget _headline({
    required bool failed,
    required bool active,
    required Color accent,
  }) {
    final (label, color) = switch (item.phase) {
      DownloadPhase.queued => ('في الانتظار', SafiColors.muted),
      // بينزل بجد ولا لسه بيبدأ؟ قبل كده كان بيقول «بينزل» و0% من غير
      // سرعة، والمستخدم يقعد يستنى وهو مش عارف هو شغال ولا واقف.
      DownloadPhase.running =>
        item.starting ? ('بيبدأ', SafiColors.gold) : ('بينزل', SafiColors.gold),
      DownloadPhase.paused => ('متوقف', SafiColors.gold),
      DownloadPhase.done => ('تم', SafiColors.green),
      // فشل بجملة جاهزة (تنزيل مباشر): بنقول «فشل» وبنعرض الجملة، بدل ما
      // الصف يفضل «متوقف» من غير سبب.
      DownloadPhase.failed =>
        (item.friendlyMessage ||
                ErrorMapper.friendlyTitle(item.message) != null)
            ? ('فشل', SafiColors.red)
            : ('متوقف', SafiColors.muted),
      DownloadPhase.cancelled => ('ملغي', SafiColors.muted),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          maxLines: failed ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: SafiText.cardTitle,
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(SafiRadius.chip),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                _statusLine(),
                maxLines: _statusLines,
                overflow: TextOverflow.ellipsis,
                style: SafiText.meta.copyWith(
                  color: failed ? const Color(0xFFE8A0A0) : SafiColors.muted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// شريط بيمشي من غير نسبة: الدمج مش بيبلّغ نسبة، فالشريط الواقف عند
  /// ١٠٠٪ كان بيبان كأنه واقف.
  Widget _indeterminateBar(Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        minHeight: 4,
        backgroundColor: Colors.white.withValues(alpha: 0.07),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }

  Widget _bar(Color color, double value) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: 4,
        backgroundColor: Colors.white.withValues(alpha: 0.07),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }

  /// سبب التوقف للمستخدم العادي: جملة ودّية واحدة بس.
  ///
  /// «مفيش نت»، «مفيش مساحة»، أو «الفيديو مش متاح». مفيش كود
  /// خطأ ولا كلمة تقنية ولا إنجليزي على الكارت. التفاصيل الخام (المرحلة،
  /// الـselector، رسالة المحرك، إصدار المحرك، ffmpeg، المساحة) بقت في صفحة
  /// الأدمن، وبتتفتح بقفل الشاشة.
  Widget _errorBox(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: const Color(0x1FF87171),
        borderRadius: BorderRadius.circular(SafiRadius.small),
        border: Border.all(color: const Color(0x40F87171)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: SafiColors.red,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              // جملة الدمج جاهزة للمستخدم زي ما هي؛ وفشل المحرك بيفضل
              // محايد والسبب الخام في صفحة الأدمن.
              item.friendlyMessage
                  ? (item.message ?? '')
                  : (ErrorMapper.friendlyTitle(item.message) ?? ''),
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.5,
                color: Color(0xFFFCA5A5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// سطر الترجمة: الاسم واللغة، وبيدوس عليه المستخدم يقرا النص.
  Widget _subtitleLine() {
    final language = item.subtitleLanguage;
    final onDisk = item.subtitleOnDisk;
    return InkWell(
      onTap: onOpenSubtitle,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Icon(
              Icons.subtitles_outlined,
              size: 14,
              color: onDisk ? SafiColors.gold : SafiColors.muted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                language.isEmpty ? 'الترجمة' : 'الترجمة · $language',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: onDisk ? SafiColors.gold : SafiColors.muted,
                ),
              ),
            ),
            if (onDisk)
              const Icon(
                Icons.open_in_new_rounded,
                size: 13,
                color: SafiColors.gold,
              ),
            if ((item.transcriptPath ?? '').isNotEmpty) ...[
              const SizedBox(width: 10),
              InkWell(
                onTap: onOpenTranscript,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    'النص والترجمة',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: SafiColors.gold,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// سطر ملاحظة على صف خلص: بيقول إيه اللي حصل فعلًا (زي «الحرق ماحصلش»)
  /// من غير ما يبقى شكله فشل.
  Widget _noteLine() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, size: 14, color: SafiColors.muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            item.message ?? '',
            style: const TextStyle(
              fontSize: 11,
              height: 1.5,
              color: SafiColors.muted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _actions({required bool failed, required bool active}) {
    if (active) {
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.pause_rounded,
              label: 'إيقاف مؤقت',
              color: SafiColors.gold,
              onTap: onPause,
            ),
          ),
          const SizedBox(width: 8),
          _Small(
            icon: Icons.stop_rounded,
            label: 'إلغاء التنزيل',
            color: SafiColors.muted,
            onTap: onCancel,
          ),
        ],
      );
    }
    if (item.isPaused) {
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.play_arrow_rounded,
              label: 'استكمال',
              color: SafiColors.gold,
              onTap: onResume,
            ),
          ),
          const SizedBox(width: 8),
          _Small(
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
            child: _Primary(
              icon: Icons.arrow_upward_rounded,
              label: 'قدّم',
              color: SafiColors.gold,
              onTap: onMoveUp,
            ),
          ),
          const SizedBox(width: 8),
          _Small(
            icon: Icons.arrow_downward_rounded,
            label: 'أخّر',
            color: SafiColors.muted,
            onTap: onMoveDown,
          ),
          const SizedBox(width: 8),
          _Small(
            icon: Icons.delete_outline,
            label: 'حذف',
            color: SafiColors.muted,
            onTap: onRemove,
          ),
        ],
      );
    }
    if (failed) {
      // الإعادة اليدوية زرار صغير جنب الحذف، مش الطريق الأساسي. ومابيتزرّش
      // أصلًا لو مفيش رابط محفوظ نعيد بيه: زرار مش بيعمل حاجة أسوأ من
      // مفيش زرار.
      final retryable =
          (item.url?.isNotEmpty == true) || (item.playUrl?.isNotEmpty == true);
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.delete_outline_rounded,
              label: 'حذف من القائمة',
              color: SafiColors.muted,
              onTap: onRemove,
            ),
          ),
          if (onRetry != null && retryable) ...[
            const SizedBox(width: 8),
            _Small(
              icon: Icons.refresh_rounded,
              label: 'إعادة المحاولة',
              color: SafiColors.gold,
              onTap: onRetry,
            ),
          ],
        ],
      );
    }
    if (item.phase == DownloadPhase.done) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // فتح ومشاركة بيحتاجوا مسار حقيقي. لو المسار مش معروف (سجل قديم
              // أو الملف اتمسح) مفيش زرار بيعمل حاجة فاضية — بنسيب المجلد
              // والحذف بس.
              if (item.savedPath?.isNotEmpty == true) ...[
                Expanded(
                  child: _Primary(
                    icon: Icons.play_arrow_rounded,
                    label: 'فتح',
                    color: SafiColors.gold,
                    onTap: onOpen,
                  ),
                ),
                const SizedBox(width: 8),
                _Small(
                  icon: Icons.ios_share_rounded,
                  label: 'مشاركة',
                  color: SafiColors.muted,
                  onTap: onShare,
                ),
                const SizedBox(width: 8),
              ],
              _Small(
                icon: Icons.folder_open_rounded,
                label: 'المجلد',
                color: SafiColors.muted,
                onTap: onOpenFolder,
              ),
            ],
          ),
          // مشغّل تاني على الجهاز: اختيار صريح، مش المسار الأساسي.
          if (onOpenExternal != null) ...[
            const SizedBox(height: 8),
            _Small(
              icon: Icons.open_in_new_rounded,
              label: 'مشغّل تاني',
              color: SafiColors.muted,
              onTap: onOpenExternal,
              wide: true,
            ),
          ],
          // ترجمة لملف نزل خلاص: بتظهر بس لما تكون فيه لغات معروفة ولسه
          // مفيش ترجمة محفوظة على القرص. المسار لوحده مش دليل — الصف كان
          // بيخفي الزرار ويقول «معاها» والملف مش موجود.
          if (onSubtitle != null &&
              !item.subtitleOnDisk &&
              item.subtitleTracks.isNotEmpty) ...[
            const SizedBox(height: 8),
            _Small(
              icon: Icons.subtitles_outlined,
              label: 'ترجمة',
              color: SafiColors.gold,
              onTap: onSubtitle,
              wide: true,
            ),
          ],
          const SizedBox(height: 8),
          _Small(
            icon: Icons.delete_outline,
            label: 'حذف من القائمة',
            color: SafiColors.muted,
            onTap: onRemove,
            wide: true,
          ),
        ],
      );
    }
    return _Primary(
      icon: Icons.delete_outline,
      label: 'حذف',
      color: SafiColors.muted,
      onTap: onRemove,
    );
  }

  /// سطر الحالة بياخد سطرين لما يكون ملاحظة (جودة أقل، تحديث المحرك)، عشان
  /// الجملة ماتتقصّش وهي أهم حاجة المستخدم محتاج يقراها.
  int get _statusLines {
    if (item.phase == DownloadPhase.done && item.lowerQuality) {
      return 2;
    }
    if (item.phase == DownloadPhase.running &&
        (item.updatingEngine || item.merging)) {
      return 2;
    }
    return 1;
  }

  String _statusLine() {
    switch (item.phase) {
      case DownloadPhase.queued:
        if (item.retrying) return 'بيحاول تاني…';
        return 'مستني دوره في الطابور.';
      case DownloadPhase.paused:
        return 'متوقف عند ${item.percent.toStringAsFixed(0)}%، والتكميل بيكمّل من نفس النقطة.';
      case DownloadPhase.running:
        // لسه مفيش رقم من المحرك: بنقول الحقيقة بدل «- -».
        if (item.starting) return 'بنجهّز التنزيل…';
        // النت قطع: الصف بيفضل شغّال ومستني، مش فاشل. المحرك بيكمّل من نفس
        // النقطة أول ما الشبكة ترجع.
        if (item.waitingNetwork) return 'مستني الشبكة…';
        if (item.updatingEngine) return 'المحرك قديم — بحدّثه وأحاول تاني…';
        if (item.merging) return 'بيدمج الصورة والصوت…';
        final parts = <String>[
          formatSpeed(item.speedBytesPerSecond),
          formatEta(item.etaSeconds),
        ];
        if (item.isDemo) parts.add('عرض');
        return parts.join(' · ');
      case DownloadPhase.done:
        // الجودة اللي نزل بيها فعلاً، من نفس الحقول اللي الطلب اتبني بيها.
        final quality = downloadedQualityLine(
          isAudio: item.isAudio,
          height: item.height,
          label: item.label,
          audioQuality: item.audioQuality,
        );
        if (item.lowerQuality) {
          return quality == null
              ? 'نزل بجودة أقل لأن الدمج مش متاح'
              : '$quality · الدمج مش متاح فالجودة أقل';
        }
        // المكان الحقيقي: مجلد صافي اللي بيبان في الجاليري، أو مساحة
        // التطبيق لو النشر ماحصلش.
        final path = item.savedPath ?? '';
        final inSafiFolder =
            path.contains('/Movies/Safi/') ||
            path.contains('/Music/Safi/') ||
            path.startsWith('Movies/') ||
            path.startsWith('Music/');
        // مساحة التطبيق (/data/...) مش مجلد صافي اللي بيبان في الجاليري.
        final publicPath = inSafiFolder && !path.contains('/data/');
        final where = publicPath ? 'محفوظ في مجلد Safi' : 'محفوظ جوّه التطبيق';
        final base = quality == null ? where : '$quality · $where';
        return base;
      case DownloadPhase.failed:
        // الجملة الودّية في الصندوق تحت هي كل اللي المستخدم بيشوفه؛
        // مفيش سطر تاني يقول نفس الحاجة بشكل تقني.
        return '';
      case DownloadPhase.cancelled:
        return 'اتلغى، والملف ما اتحفظش.';
    }
  }
}

/// دايرة الحالة على يمين الكارت.
class _StateBadge extends StatelessWidget {
  const _StateBadge({required this.phase, required this.accent});

  final DownloadPhase phase;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final icon = switch (phase) {
      DownloadPhase.running => Icons.downloading_rounded,
      DownloadPhase.paused => Icons.pause_rounded,
      DownloadPhase.queued => Icons.schedule_rounded,
      DownloadPhase.done => Icons.check_rounded,
      DownloadPhase.failed => Icons.priority_high_rounded,
      DownloadPhase.cancelled => Icons.remove_rounded,
    };
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 18, color: accent),
    );
  }
}

/// الإجراء الأساسي: عرض الكارت، لون الحالة، ولمسة واحدة.
class _Primary extends StatelessWidget {
  const _Primary({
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
    // من غير نداء مفيش زرار شغّال: الإجراء بيبان باهت بدل ما يبان حيّ
    // ومايعملش حاجة. نفس القاعدة في الإجراء التاني.
    return Opacity(
      opacity: onTap == null ? _disabledOpacity : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SafiRadius.small),
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(SafiRadius.small),
            border: Border.all(color: color.withValues(alpha: 0.42)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// إجراء ثانوي صغير: نص وأيقونة من غير خلفية، عشان مايزاحمش الأساسي.
class _Small extends StatelessWidget {
  const _Small({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.wide = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    // من غير نداء مفيش زرار شغّال: الإجراء بيبان باهت بدل ما يبان حيّ
    // ومايعملش حاجة. نفس القاعدة في الإجراء التاني.
    return Opacity(
      opacity: onTap == null ? _disabledOpacity : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SafiRadius.small),
        child: Container(
          height: 38,
          width: wide ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SafiRadius.small),
            border: Border.all(color: color.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شفافية الإجراء اللي مالوش نداء: باين إنه مش شغّال، ولسه في مكانه.
const double _disabledOpacity = 0.38;
