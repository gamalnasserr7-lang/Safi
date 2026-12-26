import 'package:flutter/material.dart';

import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';

/// شاشة أول تشغيل: بتظهر مرة واحدة، وبتسأل عن الحاجات اللي بتفرق في أول
/// تنزيل. كل إعداد هنا بيتحفظ في StorageService زي أي إعداد تاني.
class FirstRunScreen extends StatefulWidget {
  const FirstRunScreen({
    super.key,
    required this.folders,
    required this.initialQuality,
    required this.initialClipboard,
    required this.onFinish,
  });

  final SaveFolders folders;
  final String initialQuality;
  final bool initialClipboard;
  final void Function({required String quality, required bool clipboardDetection}) onFinish;

  @override
  State<FirstRunScreen> createState() => _FirstRunScreenState();
}

class _FirstRunScreenState extends State<FirstRunScreen> {
  static const _qualities = ['1080p', '720p', '480p', '360p'];

  late String _quality = _qualities.contains(widget.initialQuality) ? widget.initialQuality : '1080p';
  late bool _clipboard = widget.initialClipboard;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 28, 18, 24),
      children: [
        const Text(
          'أهلًا في صافي',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: SafiColors.gold),
        ),
        const SizedBox(height: 8),
        const Text(
          'تنزيل فيديو وصوت من غير إعلانات ولا حساب.\nثلاث حاجات بس قبل ما تبدأ.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, height: 1.7, color: SafiColors.muted),
        ),
        const SizedBox(height: 24),
        _Block(
          title: 'الجودة الافتراضية',
          hint: 'بتتفتح عليها شاشة الجودة، وتقدر تغيّرها قبل أي تنزيل.',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final quality in _qualities)
                InkWell(
                  onTap: () => setState(() => _quality = quality),
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: _quality == quality ? SafiColors.goldDim : Colors.transparent,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: _quality == quality ? const Color(0x80FFC61A) : SafiColors.line,
                      ),
                    ),
                    child: Text(
                      quality,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _quality == quality ? FontWeight.w800 : FontWeight.w400,
                        color: _quality == quality ? SafiColors.gold : SafiColors.muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Block(
          title: 'مكان الملفات',
          hint: 'أندرويد بيحفظ كل نوع في مكانه: الفيديو في مجلد الأفلام (Movies) وبيظهر في الجاليري، '
              'والصوت في مجلد الموسيقى (Music) وبيظهر في تطبيق الموسيقى وفي تطبيق الملفات.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _FolderLine(label: 'فيديو', path: widget.folders.video),
              const SizedBox(height: 4),
              _FolderLine(label: 'صوت', path: widget.folders.audio),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Block(
          title: 'كشف الروابط في الحافظة',
          hint: 'لما ترجع للتطبيق وفيه رابط منسوخ، بيعرضلك إنك تستخدمه. مقفول افتراضيًا.',
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _clipboard ? 'شغّال' : 'مقفول',
                  style: const TextStyle(fontSize: 12.5, color: SafiColors.muted),
                ),
              ),
              Switch(
                value: _clipboard,
                onChanged: (value) => setState(() => _clipboard = value),
                activeThumbColor: const Color(0xFF161616),
                activeTrackColor: SafiColors.gold,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: const Color(0xFF33363B),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: () => widget.onFinish(quality: _quality, clipboardDetection: _clipboard),
            style: FilledButton.styleFrom(
              backgroundColor: SafiColors.gold,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('يلا نبدأ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'تقدر تغيّر كل ده بعدين من الإعدادات.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, color: SafiColors.muted),
        ),
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.hint, required this.child});

  final String title;
  final String hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: const Color(0xF017181A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SafiColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(hint, style: const TextStyle(fontSize: 10.5, height: 1.6, color: SafiColors.muted)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

/// سطر واحد: نوع الملف وجنبه مكانه الحقيقي.
class _FolderLine extends StatelessWidget {
  const _FolderLine({required this.label, required this.path});

  final String label;
  final String path;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: SafiColors.muted)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            path,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 12.5, color: SafiColors.gold),
          ),
        ),
      ],
    );
  }
}
