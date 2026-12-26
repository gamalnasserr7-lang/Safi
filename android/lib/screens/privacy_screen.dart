import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/pattern_background.dart';

/// صفحة الخصوصية: كل اللي بيتحفظ وكل اللي بيطلع، بالعربي وبصراحة.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _sections = <(String, String)>[
    (
      'مفيش حساب',
      'صافي مابيسألكش عن بريد ولا اسم ولا رقم تليفون، ومفيش تسجيل دخول أصلًا.',
    ),
    (
      'مفيش تتبع ولا تحليلات',
      'مفيش أي إحصاءات استخدام، ولا أدوات تحليل، ولا إعلانات. التطبيق مابيبعتش أي حاجة عنك لأي حد.',
    ),
    (
      'مفيش سيرفر بتاعنا',
      'مفيش سيرفر لصافي في النص. التنزيل بيمشي من جهازك على طول للموقع اللي انت اختارت الرابط بتاعه.',
    ),
    (
      'ملفاتك على جهازك',
      'الملفات بتتحفظ على ذاكرة الجهاز: الفيديو في Movies/Safi وبيظهر في الجاليري، والصوت في Music/Safi وبيظهر في تطبيق الموسيقى وفي تطبيق الملفات (وعلى الأجهزة اللي قبل أندرويد 10 بيفضل جوّه مجلد التطبيق). مابتترفعش لأي مكان، ولو مسحت التطبيق الملفات بتفضل مكانها.',
    ),
    (
      'التطبيق بيتكلم مع مين',
      'المواقع اللي انت بتختارها (زي يوتيوب أو تيك توك)، وGitHub عشان تحديث محرك التنزيل وتحديث التطبيق نفسه. مفيش أي اتصال تاني.',
    ),
    (
      'اللي بيتحفظ على الجهاز',
      'سجل التنزيلات وإعداداتك (الجودة، المجلد، Wi-Fi فقط، الحجب، الخلفية، كشف الحافظة). كل ده في مساحة التطبيق، و«مسح سجل التنزيلات» بيمسحه. الملفات نفسها مش جزء من السجل.',
    ),
    (
      'تقرير الخطأ',
      'لو ضغطت «نسخ تقرير الخطأ»، بيتنسخ نص فيه إصدار التطبيق وموديل الجهاز وإصدار أندرويد ونص الخطأ. الروابط بتتشال من التقرير، ومفيش أي حاجة بتتبعت لوحدها: انت اللي بتنقل النص.',
    ),
    (
      'الصلاحيات',
      'النت (للتنزيل)، والإشعارات (عشان تشوف التقدّم)، والخدمة الأمامية (عشان التنزيل يكمّل والشاشة مقفولة). مفيش صلاحية للكاميرا ولا المايك ولا الموقع ولا جهات الاتصال.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return PatternBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('الخصوصية', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          leading: IconButton(
            icon: const Icon(Icons.arrow_forward),
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: 'رجوع',
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            for (final (title, body) in _sections)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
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
                    const SizedBox(height: 6),
                    Text(body, style: const TextStyle(fontSize: 11.5, height: 1.8, color: SafiColors.muted)),
                  ],
                ),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'مفيش حاجة هنا مخبّية: ده كل اللي التطبيق بيعمله بالبيانات.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10.5, color: SafiColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
