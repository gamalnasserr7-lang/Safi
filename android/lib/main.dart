import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'services/crash_log.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // أي خطأ في الواجهة بيتكتب في ملف على الجهاز قبل ما يتعرض، عشان يتبعت
  // زي ما هو بدل ما نخمّن سببه.
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    CrashLog.write('flutter', '${details.exceptionAsString()}\n${details.stack ?? ''}');
    previous?.call(details);
  };
  // بنسجّل وبنسيب اللي كان قبلنا يشتغل زي ما كان: true معناها «اتعالج»
  // وبيبلع الخطأ عن أي هاندلر تاني.
  final previousPlatform = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    CrashLog.write('dart', '$error\n$stack');
    return previousPlatform?.call(error, stack) ?? false;
  };
  runApp(const SafiApp());
}
