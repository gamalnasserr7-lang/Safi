import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/crash_log.dart';
import '../services/play_trace.dart';
import '../services/redact.dart';
import '../services/storage_service.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';

/// صفحة الأدمن: كل التفاصيل اللي مالهاش لازمة للمستخدم العادي.
///
/// المستخدم بيشوف جملة ودّية واحدة على الكارت. هنا بس بيبان الخطأ الخام،
/// والمرحلة اللي وقفت، والـselector، وإصدار المحرك، وحالة ffmpeg، والمساحة.
/// الصفحة مش بتفتح من أي مكان ظاهر: سبع دوسات على سطر الإصدار في الإعدادات،
/// وبعدها تأكيد بقفل الشاشة نفسه.
class AdminScreen extends StatefulWidget {
  const AdminScreen({
    super.key,
    this.service,
    this.storage,
    this.diagnosticsOverride,
    this.historyOverride,
  });

  final YtdlpService? service;
  final StorageService? storage;

  /// بيانات جاهزة للعرض (بتستخدمها الاختبارات والصور، مش التطبيق).
  final Diagnostics? diagnosticsOverride;
  final List<DiagRecord>? historyOverride;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  late final YtdlpService _service = widget.service ?? YtdlpService();
  late final StorageService _storage = widget.storage ?? StorageService();

  Diagnostics? _diagnostics;
  List<DiagRecord> _history = const <DiagRecord>[];
  /// آخر انهيار مكتوب في ملف على الجهاز (فاضي = مفيش انهيار).
  String _crash = '';
  bool _loading = true;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.diagnosticsOverride != null) {
      if (!mounted) return;
      setState(() {
        _diagnostics = widget.diagnosticsOverride;
        _history = widget.historyOverride ?? const <DiagRecord>[];
        _loading = false;
      });
      return;
    }
    final diagnostics = await _service.diagnostics();
    final history = widget.historyOverride ?? await _storage.loadDiag();
    final crash = await CrashLog.read();
    if (!mounted) return;
    setState(() {
      _diagnostics = diagnostics;
      _history = history;
      _crash = crash;
      _loading = false;
    });
  }

  /// نص التقرير اللي بيتنسخ أو بيتصدّر: كل اللي على الشاشة في نص واحد.
  String _reportText() {
    final d = _diagnostics;
    final buffer = StringBuffer();
    buffer.writeln('Safi admin report');
    buffer.writeln('--- live ---');
    if (d == null) {
      buffer.writeln('diagnostics unavailable');
    } else {
      buffer.writeln('yt-dlp: ${d.ytdlp ?? '?'}');
      buffer.writeln('ffmpeg binary: ${d.ffmpegBinary}');
      buffer.writeln('ffmpeg dir: ${d.ffmpegDir}');
      buffer.writeln('ffmpeg usr/bin: ${d.ffmpegBinList.isEmpty ? 'missing' : d.ffmpegBinList}');
      buffer.writeln('free bytes: ${d.freeBytes}');
      buffer.writeln('staging: ${d.stagingPath}');
      buffer.writeln('last stage: ${d.lastStage}');
      buffer.writeln('last selector: ${d.lastSelector}');
      buffer.writeln('last error: ${d.lastError}');
      buffer.writeln('probe timings: ${d.probeTimings.isEmpty ? '(no probe yet)' : d.probeTimings}');
      buffer.writeln(
        'prepare timings: ${d.prepareTimings.isEmpty ? '(no watch attempt yet)' : d.prepareTimings}',
      );
      buffer.writeln('last crash: ${_crash.isEmpty ? '(none)' : _crash}');
      if (d.report.isNotEmpty) {
        buffer.writeln('--- environment ---');
        buffer.writeln(d.report);
      }
    }
    // أثر التشغيل: سطور SAFI_PLAY بالصيغة اللي بتتقرا آليًا.
    final playTrace = PlayTrace.instance.text();
    if (playTrace.isNotEmpty) {
      buffer.writeln('--- play trace (dart clock) ---');
      buffer.writeln(playTrace);
    }
    // أثر الفحص: الجودات والترجمات، كل واحدة بقسمها.
    final discoveryTrace = DiscoveryTrace.instance.text();
    if (discoveryTrace.isNotEmpty) {
      buffer.writeln('--- quality/subtitle trace (dart clock) ---');
      buffer.writeln(discoveryTrace);
    }
    // الأرقام المشتقة من آخر محاولة: أسماء بتقول اللي بيتقاس فعلًا.
    final metrics = derivePlayMetrics(PlayTrace.instance.currentText());
    if (!metrics.isEmpty) {
      buffer.writeln('--- derived (last attempt) ---');
      buffer.writeln(metrics.line);
    }
    final nativeTrace = d?.playTraceNative ?? '';
    if (nativeTrace.isNotEmpty) {
      buffer.writeln('--- play trace (native clock) ---');
      buffer.writeln(nativeTrace);
    }
    if (_history.isNotEmpty) {
      buffer.writeln('--- attempts ---');
      for (final record in _history) {
        buffer.writeln(
          '${record.at.toIso8601String()} | ${record.title} | '
          'stage=${record.stage} | selector=${record.selector} | ${record.message}',
        );
      }
    }
    // مفيش رابط موقّع ولا هيدر سرّي بيطلع من التطبيق، في النص ولا في الملف.
    return redactText(buffer.toString());
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _reportText()));
    if (!mounted) return;
    _snack('اتنسخ التقرير.');
  }

  /// الزرار الواحد اللي بيسلّم التقرير: بيفتح شيت المشاركة بتاع النظام
  /// بالنص كامل، فيبعته المستخدم على واتساب أو تيليجرام على طول.
  Future<void> _share() async {
    final ok = await _service.shareText(_reportText());
    if (!mounted) return;
    _snack(ok ? 'اختار التطبيق اللي هتبعت عليه.' : 'مقدرتش أفتح المشاركة. جرّب «انسخ التقرير».');
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final path = await _service.exportDiagnostics();
    if (!mounted) return;
    setState(() => _exporting = false);
    _snack(path == null || path.isEmpty ? 'مقدرتش أصدّر الملف.' : 'اتحفظ: $path');
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text, style: const TextStyle(fontSize: 12.5)),
          backgroundColor: const Color(0xFF1B1C1F),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SafiColors.background,
      appBar: AppBar(
        backgroundColor: SafiColors.background,
        elevation: 0,
        title: const Text('الأدمن', style: SafiText.section),
        iconTheme: const IconThemeData(color: SafiColors.text),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: SafiColors.gold))
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
              children: [
                // الأول والأوضح: ابعت التقرير. الباقي تحته كاختيارات تانية.
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _share,
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: const Text(
                      'ابعت التقرير',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: SafiColors.gold,
                      foregroundColor: const Color(0xFF191307),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'بيفتح شيت المشاركة بنص التقرير كامل، ابعته زي ما هو.',
                    style: TextStyle(fontSize: 10.5, color: SafiColors.muted),
                  ),
                ),
                const SizedBox(height: 12),
                _card(
                  title: 'الجهاز',
                  children: [
                    _row('إصدار المحرك', _diagnostics?.ytdlp ?? 'غير معروف'),
                    _row(
                      'ffmpeg',
                      _diagnostics == null
                          ? 'غير معروف'
                          : (_diagnostics!.ffmpegBinary ? 'موجود' : 'ناقص'),
                      ok: _diagnostics?.ffmpegBinary,
                    ),
                    _row(
                      'مجلد ffmpeg',
                      _diagnostics == null
                          ? 'غير معروف'
                          : (_diagnostics!.ffmpegDir ? 'اتفك' : 'مش موجود'),
                    ),
                    _row(
                      'usr/bin',
                      (_diagnostics?.ffmpegBinList.isEmpty ?? true)
                          ? 'missing'
                          : _diagnostics!.ffmpegBinList,
                    ),
                    _row(
                      'المساحة الفاضية',
                      _diagnostics == null || _diagnostics!.freeBytes < 0
                          ? 'غير معروف'
                          : formatBytes(_diagnostics!.freeBytes),
                    ),
                    _row('مجلد التنزيل المؤقت', _diagnostics?.stagingPath ?? ''),
                  ],
                ),
                const SizedBox(height: 12),
                _card(
                  title: 'آخر محاولة',
                  children: [
                    _row('المرحلة', _diagnostics?.lastStage.isEmpty ?? true ? '-' : _diagnostics!.lastStage),
                    // توقيت آخر فحص: بيفضل ظاهر حتى لو الفحص لسه معلّق، فبيقول
                    // لنا هو بدأ امتى ووقف فين.
                    _row(
                      'توقيت آخر فحص',
                      (_diagnostics?.probeTimings.isEmpty ?? true)
                          ? 'لسه مفيش فحص'
                          : _diagnostics!.probeTimings,
                    ),
                    // خط زمني لمسار «شاهد دلوقتي»: من غير الأرقام دي أي كلام
                    // عن بطء التشغيل يبقى تخمين.
                    _row(
                      'توقيت التجهيز',
                      (_diagnostics?.prepareTimings.isEmpty ?? true)
                          ? 'لسه مفيش مشاهدة'
                          : _diagnostics!.prepareTimings,
                    ),
                    _row(
                      'الـselector',
                      _diagnostics?.lastSelector.isEmpty ?? true ? '-' : _diagnostics!.lastSelector,
                    ),
                  ],
                ),
                if ((_diagnostics?.lastError.isNotEmpty ?? false)) ...[
                  const SizedBox(height: 10),
                  _mono(_diagnostics!.lastError),
                ],
                const SizedBox(height: 12),
                _card(
                  title: 'آخر انهيار',
                  children: [
                    if (_crash.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'مفيش انهيار مسجّل على الجهاز.',
                          style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                        ),
                      )
                    else
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'ده نص الملف اللي بيتكتب تلقائي لما التطبيق يقفل من غير سبب واضح. انسخه وابعته.',
                          style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                        ),
                      ),
                  ],
                ),
                if (_crash.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _mono(_crash),
                ],
                const SizedBox(height: 12),
                _card(
                  title: 'آخر المحاولات الفاشلة (${_history.length})',
                  children: [
                    if (_history.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'مفيش محاولات محفوظة.',
                          style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                        ),
                      ),
                    for (final record in _history) _historyRow(record),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _copy,
                        icon: const Icon(Icons.copy_all_rounded, size: 16),
                        label: const Text('انسخ التقرير', style: TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: SafiColors.gold,
                          side: BorderSide(color: SafiColors.gold.withValues(alpha: 0.4)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _exporting ? null : _export,
                        icon: _exporting
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.save_alt_rounded, size: 16),
                        label: const Text('صدّر ملف', style: TextStyle(fontSize: 12)),
                        style: FilledButton.styleFrom(
                          backgroundColor: SafiColors.gold,
                          foregroundColor: const Color(0xFF191307),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _load,
                  child: const Text(
                    'حدّث البيانات',
                    style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                  ),
                ),
                                _card(
                  title: 'أثر الفحص: جودات وترجمات',
                  children: [
                    if (DiscoveryTrace.instance.text().isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'لسه مفيش فحص مسجّل.',
                          style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                        ),
                      )
                    else
                      _mono(DiscoveryTrace.instance.text()),
                  ],
                ),
                const SizedBox(height: 12),
                _card(
                  title: 'أثر التشغيل (SAFI_PLAY)',
                  children: [
                    if (PlayTrace.instance.text().isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'لسه مفيش تشغيل مسجّل من التطبيق ده.',
                          style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                        ),
                      )
                    else
                      _mono(PlayTrace.instance.text()),
                    if ((_diagnostics?.playTraceNative ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _mono(_diagnostics!.playTraceNative),
                    ],
                  ],
                ),
              ],
            ),
    );
  }

  Widget _card({required String title, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: SafiColors.surface,
        borderRadius: BorderRadius.circular(SafiRadius.card),
        border: Border.all(color: SafiColors.edge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: SafiText.section.copyWith(fontSize: 13)),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool? ok}) {
    final color = ok == null
        ? SafiColors.text
        : (ok ? SafiColors.green : SafiColors.red);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: const TextStyle(fontSize: 11, color: SafiColors.muted),
            ),
          ),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                value,
                style: TextStyle(fontSize: 11.5, color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mono(String text) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: const Color(0xFF111317),
        borderRadius: BorderRadius.circular(SafiRadius.small),
        border: Border.all(color: SafiColors.line),
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 10,
            height: 1.45,
            color: Color(0xFFC9C3B8),
          ),
        ),
      ),
    );
  }

  Widget _historyRow(DiagRecord record) {
    final time = '${record.at.year}-${record.at.month.toString().padLeft(2, '0')}-'
        '${record.at.day.toString().padLeft(2, '0')} '
        '${record.at.hour.toString().padLeft(2, '0')}:'
        '${record.at.minute.toString().padLeft(2, '0')}';
    final firstLine = record.message.split(RegExp(r'[\r\n]+')).firstWhere(
          (line) => line.trim().isNotEmpty,
          orElse: () => '',
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
      decoration: BoxDecoration(
        color: SafiColors.surfaceAlt,
        borderRadius: BorderRadius.circular(SafiRadius.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${record.title.isEmpty ? 'بدون عنوان' : record.title} · $time',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SafiColors.text),
          ),
          const SizedBox(height: 3),
          Text(
            'stage=${record.stage} · selector=${record.selector}',
            style: const TextStyle(fontSize: 10, color: SafiColors.muted),
          ),
          if (firstLine.isNotEmpty) ...[
            const SizedBox(height: 4),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                firstLine.length > 160 ? '${firstLine.substring(0, 160)}…' : firstLine,
                style: const TextStyle(fontSize: 10, height: 1.4, color: Color(0xFFC9C3B8)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
