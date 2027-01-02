import 'dart:io';

import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/download_progress.dart';
import '../services/error_mapper.dart';
import '../services/subtitles.dart';
import '../services/title_clean.dart';
import '../services/youtube_links.dart';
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
    this.onActions,
    this.onSubtitle,
    this.onOverrideNetwork,
    this.onOpenSubtitle,
    this.onOpenTranscript,
    this.onExportPdf,
    this.onDismissMissing,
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

  /// شيت الأفعال (الثلاث نقط): لما يبقى موجود، الزرار بيفتحه بدل القايمة
  /// الصغيرة. الشيت بيوري صورة الفيديو وعنوانه ومصدره، وكل فعل بأيقونته.
  final VoidCallback? onActions;


  /// جلب ترجمة لملف نزل خلاص. بيظهر بس لما يكون فيه لغات متاحة ولسه
  /// مفيش ترجمة محفوظة مع الملف.
  final VoidCallback? onSubtitle;

  /// حفظ الترجمة كملف PDF.
  final VoidCallback? onExportPdf;

  /// شيل علامة «الملف مش موجود على الجهاز» من الصف. المستخدم هو اللي
  /// بيقرّر إن الملف راح، أو إن الفحص غلط والملف موجود في مكان تاني.
  final VoidCallback? onDismissMissing;

  /// «نزّل دلوقتي» على صف ممسوك «في انتظار Wi-Fi»: تجاوز بلمسة واحدة.
  final VoidCallback? onOverrideNetwork;

  /// فتح ملف الترجمة اللي نزل مع الفيديو وقراءة نصه.
  final VoidCallback? onOpenSubtitle;

  /// فتح النص الكامل (الترجمة + النص الأصلي) في شاشة قراءة.
  final VoidCallback? onOpenTranscript;

  /// الدرع: تسليم الملف للتطبيق المساعد (شيل موسيقى / تمويه). مابيظهرش
  /// على كارت نص: مالوش معنى على ملف نص.

  @override
  /// مصادر الصورة الثلاثة بالترتيب: الملف المحلي، الرابط المحفوظ، وصورة
  /// الفيديو من معرّفه. الصوت مالوش صورة.
  File? get _localThumb {
    final path = (item.thumbPath ?? '').trim();
    if (item.isAudio || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() ? file : null;
  }

  String get _remoteThumb {
    if (item.isAudio) return '';
    final saved = (item.thumbnailUrl ?? '').trim();
    return saved.isNotEmpty ? saved : youtubeThumbUrl(item.videoId);
  }

  bool get _hasPicture => _localThumb != null || _remoteThumb.isNotEmpty;

  /// صورة مصغّرة صغيرة للصف الشغّال.
  Widget _runningThumb() {
    final local = _localThumb;
    final remote = _remoteThumb;
    Widget fallback() => Container(
          width: _thumbWidth,
          height: _thumbHeight,
          color: Colors.white.withValues(alpha: 0.06),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: _thumbWidth,
        height: _thumbHeight,
        child: local != null
            ? Image.file(
                local,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) => fallback(),
              )
            : Image.network(
                remote,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => fallback(),
              ),
      ),
    );
  }

  static const double _thumbWidth = 44;
  static const double _thumbHeight = 26;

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

    // الصف الخلصان له شكل تاني: صورة 16:9 + عنوان + سطر معلومات واحد.
    // الحالات الشغالة بتفضل على الكارت اللي فيه الشريط والأزرار.
    if (done) {
      return _completedRow(context);
    }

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
              // صورة الفيديو وهو بينزّل: الصف كان بيوريها بعد ما تتحفظ على
              // الجهاز بس، فالمستخدم كان بيشوف أيقونة رمادية طول التنزيل.
              // صغيرة ومحدودة العرض عشان العنوان مايتزقّش على ٣٦٠dp.
              if (_hasPicture) ...[
                _runningThumb(),
                const SizedBox(width: 8),
              ],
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
              // نسبة فاضية (0%) وهي مش بتتحرك مش معلومة: بتتشال والصف
              // بيقول مرحلته في السطر اللي تحت بدلها.
              // الصفر الثابت جنب شريط ماشي كذبة: بيقول «٠٪» والصف بيعمل
              // حاجة. في حالة التجهيز الرقم بيتخفي والشريط بيتكلم.
              if (active &&
                  !item.starting &&
                  item.prepStage.isEmpty &&
                  item.percent > 0) ...[
                const SizedBox(width: 8),
                // النسبة بتصغر بدل ما تزقّ سطر الحالة: على ٣٦٠dp بخط ١.٣
                // كانت بتاخد نص العرض، وسطر السرعة يتقص.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 62),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '${item.percent.toStringAsFixed(0)}%',
                      style: SafiText.percent,
                    ),
                  ),
                ),
              ],
            ],
          ),
          // سطر الحالة سطر كامل بعرض الكارت، مش جوّه الهيدر: الشارة
          // والنسبة كانوا بيسحبوا العرض منه، وعلى ٣٦٠dp بخط ١.٣ كان بيتقص.
          const SizedBox(height: 4),
          // سطر كامل بعرض الكارت، من غير أيقونة: الأيقونة كانت بتاكل عرض
          // وارتفاع، والسطر نفسه هو المعلومة.
          Text(
            _statusLine(),
            key: const ValueKey<String>('row-status'),
            maxLines: _statusLines,
            overflow: TextOverflow.ellipsis,
            style: SafiText.meta.copyWith(
              color: failed ? const Color(0xFFE8A0A0) : SafiColors.muted,
            ),
          ),
          // ملف الترجمة اللي نزل مع الفيديو: سطر لوحده بيتقري بالدوس عليه.
          // الصف بيتبني من `subtitlePath` المحفوظ، فبيفضل ظاهر بعد إعادة
          // تشغيل التطبيق — ولو الملف مش موجود بنقول السبب بدل زرار ميت.
          if ((item.subtitlePath ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            _subtitleLine(context),
          ],
          // الشريط بس وهو شغّال أو متوقف. «تم» مابياخدش شريط أخضر بعرض
          // الكارت: الصف الخلصان بيبقى هادي ومضغوط، وأربعة أو خمسة يبانوا
          // على شاشة واحدة.
          if (active || item.isPaused) ...[
            const SizedBox(height: 11),
            // قبل أول بايت (تجهيز/استخراج/تبديل مصدر) مفيش نسبة حقيقية:
            // شريط بيمشي من غير رقم بدل شريط واقف عند ٠٪.
            if ((item.merging && item.phase == DownloadPhase.running) ||
                (item.phase == DownloadPhase.running &&
                    (item.starting ||
                        item.prepStage.isNotEmpty ||
                        item.percent <= 0)))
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
          // «تم» بس فيه حاجة تتقال (الإظهار ماحصلش): سطر هادي، مش صندوق خطأ.
          if (done && (item.message ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            _noteLine(),
          ],
          const SizedBox(height: 11),
          _actions(context, failed: failed, active: active),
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
      // المرحلة الحقيقية بدل «بيبدأ» المبهمة: قبل ما المحرك يرد إحنا
      // بنجهّز الملف، وبعد ما يرد إحنا بنستخرج الرابط من يوتيوب. الاتنين
      // ممكن ياخدوا وقت، والمستخدم لازم يعرف هو واقف فين.
      // القص بيحصل بعد ما التنزيل يخلص، والصف بيقولها بدل «تم» وهو لسه
      // بيقص الملف.
      DownloadPhase.done when item.trimming => ('بيقص', SafiColors.gold),
      DownloadPhase.done when item.postStage.isNotEmpty => ('بيجهّز', SafiColors.gold),
      DownloadPhase.running => item.starting
          ? (item.ackMs == null
                ? ('بيجهّز', SafiColors.gold)
                : ('بيستخرج', SafiColors.gold))
          : ('بينزل', SafiColors.gold),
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
          // الكارت كان بيعرض العنوان الخام، فعنوان فيسبوك اللي فيه عدّادات
          // («55K views · 454 reactions | …») كان بيوصل للمستخدم زي ما هو.
          displayTitle(item.title),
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

  /// تأكيد الحذف من القائمة: خطوة واحدة، وبتقول الملف بيفضل على الجهاز.
  /// صف «تم التنزيل»: صورة 16:9 بحجم 112×63، عنوان سطرين، وسطر معلومات
  /// واحد (النوع، المدة، الحجم، الجودة)، وقائمة ⋮ على الشمال.
  Widget _completedRow(BuildContext context) {
    // الإظهار شغّال: السطر بيقول المرحلة، والزرار بيبطلها. الصف المنزّل
    // مالوش «إيقاف مؤقت»، فالإلغاء هو الإجراء الوحيد اللي ينفع هنا.
    final burning = item.postStage == PostStage.burn.name;
    // الصورة المصغّرة بترتيب الأولوية:
    //   ١) الملف اللي نزّل مع الفيديو واتحفظ على الجهاز: بيشتغل بعد إعادة
    //      التشغيل ومن غير نت، ومفيش طلب شبكة لكل صف.
    //   ٢) الرابط اللي اتحفظ مع العنصر وقت التنزيل (للصفوف القديمة).
    //   ٣) أيقونة النوع زي الأول.
    // مفيش مكان بيتوقف مستني صورة، وفشل الصورة مش فشل للصف.
    final String localPath =
        item.isAudio ? '' : (item.thumbPath ?? '').trim();
    final File? localFile = localPath.isEmpty
        ? null
        : (File(localPath).existsSync() ? File(localPath) : null);
    // ٢) رابط الصورة المحفوظ مع العنصر، وإلا صورة الفيديو من معرّفه:
    //    الصف بيوري صورة الفيديو وهو بينزّل، مش أيقونة رمادية لحد ما يخلص.
    final String saved = item.isAudio ? '' : (item.thumbnailUrl ?? '').trim();
    final String thumb = saved.isNotEmpty
        ? saved
        : (item.isAudio ? '' : youtubeThumbUrl(item.videoId));
    Widget fallbackIcon() => Icon(
          item.isAudio
              ? Icons.graphic_eq_rounded
              : Icons.play_circle_outline_rounded,
          size: 20,
          color: SafiColors.muted,
        );
    final Widget? picture = localFile != null
        ? Image.file(
            localFile,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stack) => fallbackIcon(),
          )
        : (thumb.isEmpty
            ? null
            : Image.network(
                thumb,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => fallbackIcon(),
              ));
    final size = item.savedPath == null ? null : formatBytes(item.expectedBytes);
    // ترتيب السطر زي المرجع: الحجم الأول وبعده المدة، والجودة آخر حاجة.
    final meta = <String>[
      if (size != null) size,
      if (item.durationSeconds != null && item.durationSeconds! > 0)
        formatDuration(item.durationSeconds!),
      if (item.label.trim().isNotEmpty) item.label.trim(),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(15, 0, 15, 0),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SafiColors.edge, width: 0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: onOpen,
            behavior: HitTestBehavior.opaque,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 104,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: SafiColors.edge, width: 0.8),
                ),
                child: picture == null
                    ? fallbackIcon()
                    : Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          picture,
                          // شارة التشغيل فوق الصورة زي يوتيوب: الصورة بتقول
                          // إيه ده، والشارة بتقول إنه بيتشغّل هنا.
                          if (!item.isAudio)
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 18,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: GestureDetector(
              onTap: onOpen,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayTitle(item.title),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: SafiColors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (burning)
                    Text(
                      postStageLabel(PostStage.burn),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: SafiColors.gold,
                      ),
                    )
                  else
                  Wrap(
                    spacing: 5,
                    runSpacing: 1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Icon(
                        item.isAudio
                            ? Icons.music_note_rounded
                            : Icons.play_arrow_rounded,
                        size: 12,
                        color: SafiColors.muted,
                      ),
                      for (var i = 0; i < meta.length; i++) ...<Widget>[
                        if (i > 0)
                          const Text('·',
                              style: TextStyle(fontSize: 11, color: SafiColors.muted)),
                        // المدة والحجم والجودة بأرقام لاتينية: القاعدة إن
                        // الأرقام اللي بتتقري ككود تفضل لاتينية، والعربي
                        // بياخد الأرقام العربية في النص العادي بس.
                        Text(
                          meta[i],
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: SafiColors.muted,
                            fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                  // جملة «تم» اللي فيها حاجة تتقال (الترجمة مادخلتش
                  // الفيديو مثلًا): بتفضل على الصف بعد ما يخلص. السطر ده
                  // كان اتشال في ترميم الصف، والرسالة بقت بتضيع.
                  // مكان الملفات: النص والـPDF بقوا في مجلد واحد، والترجمة
                  // جنب الفيديو. السطر ده بيقولها للمستخدم بدل ما يدوّر في
                  // تلات مجلدات.
                  if ((item.transcriptPath ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'النص والـPDF في التنزيلات/مجلد الترجمات، والترجمة جنب الفيديو.',
                      style: TextStyle(fontSize: 10.5, color: SafiColors.muted),
                    ),
                  ],
                  if (item.missingOnDevice) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        const Icon(Icons.error_outline_rounded, size: 14, color: SafiColors.red),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'الملف مش موجود على الجهاز.',
                            style: TextStyle(fontSize: 11, color: SafiColors.red),
                          ),
                        ),
                        // العلامة دي استنتاج من فحص، والفحص ممكن يغلط (ملف
                        // على كارت اتشال، أو مسار اتغيّر). المستخدم يشيلها
                        // بنفسه بدل ما تفضل على الصف للأبد.
                        if (onDismissMissing != null)
                          GestureDetector(
                            onTap: onDismissMissing,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                'شيل العلامة',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: SafiColors.red,
                                  fontWeight: FontWeight.w700,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if ((item.message ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    _noteLine(),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          if (burning)
            TextButton(
              key: const ValueKey<String>('row-burn-cancel'),
              onPressed: onCancel,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: SafiColors.muted,
              ),
              child: const Text('إلغاء', style: TextStyle(fontSize: 12)),
            )
          else
          // الثلاث نقط: شيت الأفعال لما الشاشة تبعته، وإلا القايمة القديمة.
          if (onActions != null)
            IconButton(
              key: const ValueKey<String>('row-overflow'),
              tooltip: 'المزيد',
              onPressed: onActions,
              icon: const Icon(
                Icons.more_vert_rounded,
                size: 18,
                color: SafiColors.muted,
              ),
            )
          else
            _RowOverflow(
              hasTranscript: (item.transcriptPath ?? '').isNotEmpty,
              canFetchSubtitle: onSubtitle != null &&
                  !item.subtitleOnDisk &&
                  item.subtitleTracks.isNotEmpty,
              onSubtitle: onSubtitle,
              onTranscript: onOpenTranscript,
              onExportPdf: onExportPdf,
              onShare: onShare,
              onFolder: onOpenFolder,
              onRemove: () => _confirmRemove(context),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmRemove(BuildContext context) async {
    if (onRemove == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: SafiColors.surface,
          title: const Text('حذف من القائمة؟', style: TextStyle(fontSize: 15)),
          content: Text(
            'الصف هيتشال من القائمة، والملف اللي على الجهاز مابيتلمسش.',
            style: SafiText.meta,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const ValueKey<String>('row-remove-confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: SafiColors.red,
                foregroundColor: const Color(0xFF1A0606),
              ),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) onRemove!();
  }

  /// شيبس الترجمة والنص: جنب بعض في Wrap، مش سطر طويل بعنصر بعيد.
  Widget _subtitleLine(BuildContext context) {
    final fromFile = item.subtitleLanguage;
    final chosen = item.subtitle;
    final language = fromFile.isNotEmpty
        ? fromFile
        : (chosen == null ? '' : subtitleLanguageName(chosen.code, chosen.name));
    final onDisk = item.subtitleOnDisk;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _Chip(
          key: const ValueKey<String>('row-subtitle-chip'),
          icon: Icons.subtitles_outlined,
          label: language.isEmpty ? 'الترجمة' : 'الترجمة · $language',
          active: onDisk,
          onTap: () {
            if (!onDisk) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  safiSnackBar(
                    'ملف الترجمة مش موجود على الجهاز، يمكن اتمسح.',
                    duration: const Duration(milliseconds: 2200),
                  ),
                );
              return;
            }
            onOpenSubtitle?.call();
          },
        ),
        if ((item.transcriptPath ?? '').isNotEmpty)
          _Chip(
            key: const ValueKey<String>('row-transcript-chip'),
            icon: Icons.description_outlined,
            label: 'النص والترجمة',
            active: true,
            onTap: onOpenTranscript,
          ),
      ],
    );
  }

  /// سطر ملاحظة على صف خلص: بيقول إيه اللي حصل فعلًا (زي «الإظهار ماحصلش»)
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

  Widget _actions(
    BuildContext context, {
    required bool failed,
    required bool active,
  }) {
    // صف ممسوك عشان بيانات الهاتف: زرار واحد ينزّله دلوقتي، وده أهم من أي
    // زرار تاني على الصف في الحالة دي.
    if (item.waitingNetwork && item.isQueued && onOverrideNetwork != null) {
      return Row(
        children: [
          Expanded(
            child: _Primary(
              icon: Icons.bolt_rounded,
              label: 'نزّل دلوقتي',
              color: SafiColors.gold,
              onTap: onOverrideNetwork,
            ),
          ),
        ],
      );
    }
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
      // صف أكشن واحد نضيف: فتح (ذهبي)، مشاركة والمجلد (حبوب صغيرة)، و⋮
      // لكل اللي نادر. شريط «حذف من القائمة» العريض اتشال من هنا ودخل
      // القائمة، فالكارت بقى مضغوط وأربعة أو خمسة يبانوا على شاشة واحدة.
      // كارت النص ممكن يكون مساره في transcriptPath: الاتنين مسار حقيقي.
      final donePath = (item.savedPath ?? '').isNotEmpty
          ? item.savedPath
          : item.transcriptPath;
      final hasPath = (donePath ?? '').isNotEmpty;
      // العرض الحقيقي بيحدد الشكل: لو المساحة مش كفاية لكلمة مقروءة،
      // مشاركة والمجلد بينزلوا في ⋮ بدل ما يتقصّوا لـ«مشار...». زرار
      // بأيقونة من غير اسم مقروء أسوأ من عنصر في القائمة بيقول اسمه.
      return LayoutBuilder(
        builder: (context, constraints) {
          // ٣٠٠ بيكفي: زرار أساسي ١١٢ + بيّلتين + ⋮. قبل كده كان ٣٤٠
          // فالكارت العادي (٣٩٠ شاشة ناقص الحشو) كان بيقع في العرض الضيق
          // والبيّلات تستخبى في ⋮ من غير داعي.
          // الخط الكبير بيكبّر البيّلات، فالعرض المطلوب بيكبر معاه: عند
          // ١.٦ مثلًا الصف الواسع مش بيدخل، فبنروح على ⋮ بدل ما يفيض.
          final scale = MediaQuery.textScalerOf(context).scale(1.0);
          final wide = constraints.maxWidth >= 272 * scale;
          return Row(
            children: [
              // العرض الواسع: زرار أساسي بعرض ثابت (مش بيتمدّد فيقصّ
              // كلامه). العرض الضيق: الزرار الأساسي بياخد الباقي،
              // و«مشاركة» و«المجلد» بيروحوا جوّه ⋮.
              if (hasPath && wide)
                SizedBox(
                  width: 96,
                  child: _Primary(
                    icon: Icons.play_arrow_rounded,
                    label: 'فتح',
                    color: SafiColors.gold,
                    onTap:
                        onOpen,
                  ),
                )
              else if (hasPath)
                Expanded(
                  child: _Primary(
                    icon: Icons.play_arrow_rounded,
                    label: 'فتح',
                    color: SafiColors.gold,
                    onTap:
                        onOpen,
                  ),
                ),
              if (hasPath && wide) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: _Small(
                    label: 'مشاركة',
                    color: SafiColors.muted,
                    onTap: onShare,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (wide) ...[
                Flexible(
                  child: _Small(
                    label: 'المجلد',
                    color: SafiColors.muted,
                    onTap: onOpenFolder,
                  ),
                ),
                const SizedBox(width: 2),
              ],
              if (!wide && hasPath) const Spacer(),
              if (onActions != null)
                IconButton(
                  key: const ValueKey<String>('row-overflow'),
                  tooltip: 'المزيد',
                  onPressed: onActions,
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    size: 18,
                    color: SafiColors.muted,
                  ),
                )
              else
                _RowOverflow(
                  hasTranscript: (item.transcriptPath ?? '').isNotEmpty,
                  canFetchSubtitle: onSubtitle != null &&
                      !item.subtitleOnDisk &&
                      item.subtitleTracks.isNotEmpty,
                  onSubtitle: onSubtitle,
                  onTranscript: onOpenTranscript,
                  onExportPdf: onExportPdf,
                  onShare: wide ? null : onShare,
                  onFolder: wide ? null : onOpenFolder,
                  onRemove: () => _confirmRemove(context),
                ),
            ],
          );
        },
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
    // سطر السرعة والوقت بيطول مع الأرقام: سطرين بدل قص على ٣٦٠dp بخط
    // كبير. الصف بيطول شوية، ومفيش معلومة بتضيع.
    if (item.phase == DownloadPhase.running) {
      return 3;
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
        // ممسوك عشان بيانات الهاتف: السطر بيقول السبب الحقيقي بدل
        // «مستني دوره» اللي بيخلي المستخدم يستنى من غير ما يعرف ليه.
        if (item.waitingNetwork) {
          return onOverrideNetwork != null
              ? 'في انتظار Wi-Fi'
              : 'النت قطع، وهيكمّل لوحده أول ما يرجع.';
        }
        if (item.retrying) return 'بيحاول تاني…';
        return 'مستني دوره في الطابور.';
      case DownloadPhase.paused:
        return 'متوقف عند ${item.percent.toStringAsFixed(0)}%، والتكميل بيكمّل من نفس النقطة.';
      case DownloadPhase.running:
        // مرحلة محلية (دمج/قص/إظهار/تجهيز): الكلمة أهم من النسبة.
        final stage = postStageLabel(postStageFromCode(item.postStage));
        if (stage.isNotEmpty) {
          // المرحلة اللي فيها شغل طويل (قص بإعادة ترميز) بتبعت نسبتها هي،
          // والشريط الأساسي واقف على ٩٩.
          return postStageLine(stage, item.postPercent);
        }
        // لسه مفيش رقم من المحرك: بنقول الحقيقة بدل «- -».
        if (item.starting) {
          // قبل رد المحرك: بنجهّز الملف (python + yt-dlp).
          if (item.ackMs == null) return 'بنجهّز الملف…';
          // بعد الرد وقبل أول بايت: التطبيق لسه بيجيب الرابط من يوتيوب،
          // بس ده مش مرحلة يعرضها للمستخدم: من ناحيته التحميل بدأ.
          return 'بيبدأ التحميل…';
        }
        // النت قطع: الصف بيفضل شغّال ومستني، مش فاشل. المحرك بيكمّل من نفس
        // النقطة أول ما الشبكة ترجع.
        if (item.waitingNetwork) {
          return item.isQueued && onOverrideNetwork != null
              ? 'في انتظار Wi-Fi'
              : 'النت قطع، وهيكمّل لوحده أول ما يرجع.';
        }
        if (item.updatingEngine) return 'بحاول تاني…';
        if (item.merging) return 'بيجهّز الفيديو…';
        // الحجم النازل بيتشال لما تكون السرعة موجودة: النسبة فوق بتقول
        // التقدّم، والسطر على ٣٦٠dp بخط كبير كان بيتقص. السرعة والوقت
        // أهم معلومتين وهو مستني.
        final hasSpeed = formatSpeed(item.speedBytesPerSecond) != '-';
        final parts = <String>[
          if (!hasSpeed && item.downloadedBytes != null)
            formatBytes(item.downloadedBytes),
          formatSpeed(item.speedBytesPerSecond),
          formatEta(item.etaSeconds),
        ].where((part) => part != '-' && part.isNotEmpty).toList();
        if (item.isDemo) parts.add('عرض');
        // نسبة بدأت والسرعة لسه ماجتش: الكلمة من المرحلة الحقيقية اللي
        // الكوتلن بعتها (بيدوّر على الرابط، بيجيب رابط الصوت…) بدل سطر
        // عام مايقولش حاجة.
        if (parts.isEmpty) {
          if (item.prepStage.isNotEmpty) return prepStageLabel(item.prepStage);
          return item.starting ? prepStageLabel('prepare') : 'بيبدأ التحميل…';
        }
        return parts.join(' · ');
      case DownloadPhase.done:
        if (item.trimming) return 'بيقص الفيديو…';
        final doneStage = postStageLabel(postStageFromCode(item.postStage));
        if (doneStage.isNotEmpty) return doneStage;
        // الجودة اللي نزل بيها فعلاً، من نفس الحقول اللي الطلب اتبني بيها.
        final quality = downloadedQualityLine(
          isAudio: item.isAudio,
          height: item.height,
          label: item.label,
          audioQuality: item.audioQuality,
        );
        if (item.lowerQuality) {
          return quality == null ? 'نزل بجودة أقل' : '$quality · نزل بجودة أقل';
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
              // النص بيتقصّر بدل ما يعدّي العرض على شاشة ضيقة بخط كبير.
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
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

/// إجراء ثانوي صغير: نص وأيقونة من غير خلفية، عشان مايزاحمش الأساسي.
class _Small extends StatelessWidget {
  const _Small({
    this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  /// اختياري: في صف الكارت البيّلة نص بس، عشان الصف كله يعدّي في العرض
  /// المتاح من غير قص.
  final IconData? icon;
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
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SafiRadius.small),
            border: Border.all(color: color.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 5),
              ],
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


/// شيب صغير: أيقونة + نص، عرضه محكوم، ومابيكسرش السطر لو النص طويل.
class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? SafiColors.gold : SafiColors.muted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.chip),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 180),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? SafiColors.gold.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(SafiRadius.chip),
          border: Border.all(
            color: active
                ? SafiColors.gold.withValues(alpha: 0.35)
                : SafiColors.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// قائمة ⋮ على الكارت الخلصان: النص والترجمة، الدرع، وحذف بتأكيد.
class _RowOverflow extends StatelessWidget {
  const _RowOverflow({
    required this.hasTranscript,
    required this.onRemove,
    this.onExportPdf,
    this.canFetchSubtitle = false,
    this.onSubtitle,
    this.onTranscript,
    this.onShare,
    this.onFolder,
  });

  final bool hasTranscript;
  final bool canFetchSubtitle;
  final VoidCallback? onSubtitle;
  final VoidCallback? onTranscript;

  /// حفظ الترجمة كملف PDF.
  final VoidCallback? onExportPdf;

  /// في العرض الضيق بس: مشاركة والمجلد بيدخلوا القائمة بدل ما يتقصّوا.
  final VoidCallback? onShare;
  final VoidCallback? onFolder;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: const ValueKey<String>('row-overflow'),
      tooltip: 'المزيد',
      color: SafiColors.surface,
      icon: const Icon(Icons.more_vert_rounded, size: 18, color: SafiColors.muted),
      onSelected: (value) async {
        switch (value) {
          case 'transcript':
            onTranscript?.call();
          case 'export':
            onExportPdf?.call();
          case 'subtitle':
            onSubtitle?.call();
          case 'share':
            onShare?.call();
          case 'folder':
            onFolder?.call();
          case 'remove':
            onRemove();
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        if (onExportPdf != null)
          const PopupMenuItem<String>(
            value: 'export',
            child: Text('حفظ PDF', style: TextStyle(fontSize: 12.5)),
          ),
        if (hasTranscript)
          const PopupMenuItem<String>(
            value: 'transcript',
            child: Text('النص والترجمة', style: TextStyle(fontSize: 12.5)),
          ),
        if (onShare != null)
          const PopupMenuItem<String>(
            value: 'share',
            child: Text('مشاركة', style: TextStyle(fontSize: 12.5)),
          ),
        if (onFolder != null)
          const PopupMenuItem<String>(
            value: 'folder',
            child: Text('المجلد', style: TextStyle(fontSize: 12.5)),
          ),
        if (canFetchSubtitle)
          const PopupMenuItem<String>(
            value: 'subtitle',
            child: Text('ترجمة', style: TextStyle(fontSize: 12.5)),
          ),
        const PopupMenuItem<String>(
          value: 'remove',
          child: Text(
            'حذف من القائمة',
            style: TextStyle(fontSize: 12.5, color: SafiColors.red),
          ),
        ),
      ],
    );
  }
}
