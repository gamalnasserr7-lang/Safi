# صافي — نسخة Flutter (أندرويد)

واجهة تنزيل فيديو وصوت، عربية بالكامل (RTL)، بهوية زخرفية إسلامية: شبكة نجوم ثمانية ذهبية
على فحمي أخضر. بدون إعلانات، وبدون تتبع، وبدون أي سيرفر: التنزيل بيتم على الجهاز.

## التشغيل

```bash
flutter pub get
flutter run            # تجربة على جهاز أو محاكي
flutter build apk --release --split-per-abi
```

المتطلبات وخطوات إعداد الجهاز من الصفر موجودة في ملف `apk-steps-ar.md` اللي معاه.

## الهيكل

```
lib/
  app.dart                    الشل: التبويبات، الحالة، طابور التنزيل
  main.dart                   نقطة البداية
  format_utils.dart           تنسيق الأحجام والوقت
  theme/app_theme.dart        الألوان والثيم
  theme/pattern_background.dart  الزخرفة الهندسية (CustomPainter)
  models/models.dart          MediaInfo / FormatOption / DownloadItem
  services/ytdlp_service.dart الجسر إلى Kotlin (MethodChannel + EventChannel)
  screens/                    الرئيسية، التنزيلات، الإعدادات
  widgets/                    شريط البحث، كارت الرابط، شيت الصيغ، صف التنزيل
android/app/src/main/kotlin/com/safi/safi_app/
  MainActivity.kt             بيسجّل الجسر
  YtdlpPlugin.kt              youtubedl-android: قراءة الجودات، التنزيل، الإلغاء، التقدّم
```

## محرك التنزيل

الاعتماديات في `android/app/build.gradle.kts`:

```kotlin
implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")
```

المكتبة بتحزم **yt-dlp وPython** جوّه الـAPK، فالتنزيل شغال أوفلاين.
الترخيص **GPL-3.0**، يعني التطبيق لازم يفضل مفتوح المصدر لو اتوزّع.

**وضع العرض:** لو الإضافة مش موصولة (أو البناء اتعمل من غير الاعتماديتين)،
الواجهة بتشتغل ببيانات عرض معلّمة «بيانات عرض» وبتوضح في شريط أصفر إن المحرك مش موصول.
عشان تبني واجهة فقط من غير المحرك: علّق السطرين اللي فوق في `build.gradle.kts`.

## الحالة الحقيقية (مهم)

- اللي **متحقق منه هنا**: `flutter pub get`، و`flutter analyze` من غير أخطاء،
  واختبارين `flutter test` ناجحين، ومراجعة الكود سطر بسطر.
- اللي **مش متحقق منه هنا**: بناء APK، وتشغيل Kotlin على جهاز، و`youtubedl-android` نفسها.
  مفيش Android SDK على الجهاز اللي اتبنى عليه الكود، فالكوتلن مش متكمبل.
- **يوتيوب**: yt-dlp بقى محتاج JS runtime خارجي لدعم يوتيوب الكامل (issue #15012)،
  والمكتبة بتحزم Python بس. يعني يوتيوب ممكن يفشل أو يشتغل جزئيًا لحد ما نضيف حل.
- **السرعة**: التقدّم بيرجع نسبة ووقت متبقي بس؛ السرعة بتظهر «—» لحد ما نضيف حسابها.
- **الخلفية**: التنزيل بيقف لو التطبيق اتقفل؛ Foreground Service لسه مش مبني.
