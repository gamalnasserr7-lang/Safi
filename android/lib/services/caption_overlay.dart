import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;

import 'subtitles.dart';

/// ترجمة محروقة بزوايا مدورة زي مرجع المستخدم.
///
/// صيغة ass مالهاش زوايا مدورة: BorderStyle=3 بيرسم مستطيل وبس، والحشوة
/// (Outline) مابتغيّرش الشكل. فالطريق الوحيد إننا نرسم الصندوق بنفسنا.
///
/// بنرسم كل كيو صورة PNG شفافة بنفس عرض الإطار (شريط بارتفاع ٣٠٪ من تحت)،
/// وبنحطها فوق الفيديو بفلتر overlay. المكسب مش الزوايا بس:
///   • الصندوق بيلفّ على الكلام بالظبط، لأننا اللي بنقيس النص (مش libass).
///   • النص بيتشكّل بمحرك Flutter، فلام-ألف بتتصلح ومافيش مربع .notdef.
///   • نفس الكود بيرسم على أندرويد وأي منصة تانية، مش نسختين.
/// وبنفس الأرقام اللي في ستايل ass: ١٠.٥٪ هامش تحت، ٥.٥٦٪ حجم خط، أسود
/// بـ٦٠٪ تعتيم.
class CaptionOverlay {
  const CaptionOverlay({
    required this.dir,
    required this.listPath,
    required this.stripHeight,
    required this.frames,
    required this.width,
    required this.height,
  });

  /// مجلد الصور وملف الـconcat.
  final String dir;
  final String listPath;

  /// ارتفاع شريط الكابشن بالبكسل = ٠.٣ × ارتفاع الإطار.
  final int stripHeight;

  /// عدد الصور اللي اتكتبت (كيوات + فواصل).
  final int frames;
  final int width;
  final int height;
}

/// نسبة الهامش تحت، زي MarginV=76 من PlayResY=720.
const double kCaptionBottomMargin = 0.105;

/// حجم الخط كنسبة من ارتفاع الإطار.
///
/// الرقم اتظبط على مرجع المستخدم نفسه: ارتفاع حبر الكلام عنده ٤.٨٦٪ من
/// ارتفاع الإطار، والرقم القديم (٥.٥٦٪ حجم خط) طلّع الحبر ٦.٥٧٪ — أكبر
/// من اللي وافق عليه بـ٣٥٪. النسبة هنا اتظبطت بالقياس مش بالتقدير.
const double kCaptionFontFraction = 0.0411;

/// ارتفاع الشريط اللي بنرسمه من تحت الإطار. سطرين + حشوة + الهامش
/// بياخدوا حوالي ٢٨٪، فـ٣٠٪ بتسيب هامش أمان من غير ما نكبّر الصورة.
const double kCaptionStripFraction = 0.30;

const double _padXFraction = 0.014;
const double _padYFraction = 0.0026;
const double _radiusFraction = 0.010;
const double _lineHeight = 1.32;
const int _maxLines = 2;

/// لون الصندوق: أسود بـ٦٠٪ تعتيم، نفس &H66000000 في ستايل ass.
const Color _boxColor = Color(0x99000000);

/// عيلة الخط اللي بنرسم بيها. بنحمّل نفس ملف الخط اللي الإظهار بيستخدمه،
/// فاللي بيتظهر هو اللي المستخدم شايفه في المعاينة بالظبط.
const String _captionFontFamily = 'SafiCaption';
const String _captionFontAsset =
    'assets/fonts/NotoSansArabic-SemiBold.ttf';
bool _fontReady = false;

Future<void> _ensureCaptionFont() async {
  if (_fontReady) return;
  final loader = FontLoader(_captionFontFamily)
    ..addFont(rootBundle.load(_captionFontAsset));
  await loader.load();
  _fontReady = true;
}

/// بترسم كل الكيوات صور وترجّع مسارات الملفات. `null` لو مفيش كلام
/// يتعرض أو الأبعاد مش معروفة (ساعتها الإظهار بيرجع لمسار ass).
Future<CaptionOverlay?> buildCaptionOverlay({
  required List<Cue> cues,
  required int width,
  required int height,
  required String dirPath,
}) async {
  if (cues.isEmpty || width <= 0 || height <= 0) return null;
  final usable = <Cue>[
    for (final cue in cues)
      if (cue.text.trim().isNotEmpty && cue.end > cue.start) cue,
  ];
  if (usable.isEmpty) return null;
  await _ensureCaptionFont();

  final dir = Directory(dirPath);
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final stripHeight =
      (height * kCaptionStripFraction).round().clamp(1, height);

  // إطار فاضي بنفس مقاس الشريط: لازم كل الصور بنفس الأبعاد، وإلا
  // overlay بيرفض. الصورة الشفافة بتتضغط لحجم صغير جدًا.
  final blankBytes = await _encodeFrame(width, stripHeight, (canvas) {});
  final blankPath = '${dir.path}/blank.png';
  File(blankPath).writeAsBytesSync(blankBytes, flush: true);

  final buffer = StringBuffer('ffconcat version 1.0\n');
  var frames = 0;
  void addFrame(String path, double seconds) {
    buffer
      ..writeln("file '$path'")
      ..writeln('duration ${seconds.toStringAsFixed(3)}');
    frames++;
  }

  var cursor = Duration.zero;
  var index = 0;
  for (final cue in usable) {
    final start = cue.start < cursor ? cursor : cue.start;
    if (start > cursor) {
      // فاصل قبل الكيو: شريط شفاف بنفس مدته.
      addFrame(blankPath, (start - cursor).inMilliseconds / 1000.0);
    }
    final bytes = await _renderCue(cue, width, height, stripHeight);
    final path = '${dir.path}/cap_${index.toString().padLeft(5, '0')}.png';
    File(path).writeAsBytesSync(bytes, flush: true);
    addFrame(path, (cue.end - start).inMilliseconds / 1000.0);
    index++;
    cursor = cue.end;
  }
  // آخر صورة لازم تتكرر: concat بيتجاهل مدة آخر سطر.
  buffer
    ..writeln("file '$blankPath'")
    ..writeln('duration 0.100');
  buffer.writeln("file '$blankPath'");

  final listPath = '${dir.path}/captions.txt';
  File(listPath).writeAsStringSync(buffer.toString(), flush: true);
  return CaptionOverlay(
    dir: dir.path,
    listPath: listPath,
    stripHeight: stripHeight,
    frames: frames,
    width: width,
    height: height,
  );
}

/// كيو واحد: صندوق مدوّر على قد الكلام + النص فوقه، في شريط من تحت.
Future<Uint8List> _renderCue(
  Cue cue,
  int width,
  int height,
  int stripHeight,
) {
  final fontSize = height * kCaptionFontFraction;
  final painter = TextPainter(
    text: TextSpan(
      text: cue.text.replaceAll(RegExp(r'\s+'), ' ').trim(),
      style: TextStyle(
        fontFamily: _captionFontFamily,
        fontSize: fontSize,
        height: _lineHeight,
        color: Colors.white,
        // الملف نفسه SemiBold: طلب وزن تقيل هيخلّي Flutter يعمل تعتيق
        // صناعي، والنص يطلع أعرض من اللي الإظهار بيرسمه.
        fontWeight: FontWeight.w400,
        // ملف الخط مافيهوش علامة القطع (…): طلبها منه بيرسم مربع .notdef
        // في آخر السطر. الاحتياطي بياخدها من روبوتو.
        fontFamilyFallback: const <String>['Roboto', 'Noto Sans'],
      ),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
    maxLines: _maxLines,
    ellipsis: '…',
  )..layout(maxWidth: width * 0.92);

  final padX = height * _padXFraction;
  final padY = height * _padYFraction;
  final boxWidth = painter.width + padX * 2;
  final boxHeight = painter.height + padY * 2;
  final left = (width - boxWidth) / 2;
  // الشريط بيرتفع عن آخر الإطار بـ`stripHeight`، فالهامش بيتحسب من
  // قاعدة الإطار نفسها: ١٠.٥٪ من ارتفاع الإطار.
  final top = stripHeight - height * kCaptionBottomMargin - boxHeight;

  return _encodeFrame(width, stripHeight, (canvas) {
    final rect = Rect.fromLTWH(left, top, boxWidth, boxHeight);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        Radius.circular(height * _radiusFraction),
      ),
      Paint()..color = _boxColor,
    );
    painter.paint(canvas, Offset(left + padX, top + padY));
  });
}

Future<Uint8List> _encodeFrame(
  int width,
  int height,
  void Function(Canvas canvas) paint,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  paint(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}
