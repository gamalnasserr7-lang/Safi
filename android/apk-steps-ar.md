# خطوات بناء APK على جهازك

الخطوات دي مرة واحدة على الجهاز. بعد كده كل بناء جديد بيبقى أمر واحد.

## أول مرة: التنزيل والإعداد

المشروع في فولدر `android/` جوه الريبو، فكل الأوامر تحت بتتنفّذ من جوّه الفولدر ده.

1. **نزّل Flutter SDK** من `flutter.dev/docs/get-started/install` (اختار Windows أو macOS).
   فك الضغط في مسار من غير مسافات، مثل `C:\src\flutter`، وضيف `C:\src\flutter\bin` إلى `PATH`.

2. **نزّل Android Studio** من `developer.android.com/studio`، وسيب أثناء التثبيت:
   Android SDK، Android SDK Platform-Tools، Android Virtual Device.

3. **افتح SDK Manager** من Android Studio: `More Actions` ثم `SDK Manager`.
   - تبويب `SDK Platforms`: علّم على **Android 15 (API 35)** أو أحدث.
   - تبويب `SDK Tools`: علّم على **Android SDK Build-Tools** و**Android SDK Command-line Tools**.
   - اضغط `Apply` واستنى التنزيل يخلص.

4. **تأكد من JDK 17.** في Android Studio: `Settings` ثم `Build, Execution, Deployment` ثم `Build Tools` ثم `Gradle`،
   وخلي `Gradle JDK` على `jbr-17` (اللي جوه Android Studio). مش لازم تنزّل Java لوحده.

5. **اقبل تراخيص الأندرويد.** افتح Terminal واكتب:
   ```bash
   flutter doctor --android-licenses
   ```
   اضغط `y` على كل سؤال، وبعدها:
   ```bash
   flutter doctor
   ```
   لازم تلاقي علامة ✓ على Flutter و Android toolchain. أي ✗ بيقولك بالحرف إيه الناقص.

## كل مرة: بناء الـAPK

6. **افتح فولدر المشروع** (اللي فيه `pubspec.yaml`) في Terminal، وبعدها:
   ```bash
   flutter pub get
   ```

7. **وصّل الموبايل** بكابل USB، وفعّل `Developer options` ثم `USB debugging` من إعدادات الجهاز،
   أو شغّل محاكي من `Device Manager` في Android Studio. اتأكد إن الجهاز ظاهر:
   ```bash
   flutter devices
   ```

8. **جرّب التطبيق الأول** (أسرع من بناء APK):
   ```bash
   flutter run
   ```
   أول مرة بياخد وقت (5–15 دقيقة) لأنه بينزّل Gradle والتبعيات.

9. **ابني الـAPK:**
   ```bash
   flutter build apk --release --split-per-abi
   ```
   الناتج في `build/app/outputs/flutter-apk/`، وفيه ملف لكل معمارية.
   لجهاز حديث اختار `app-arm64-v8a-release.apk`.
   لو عايز ملف واحد بيشتغل على كل الأجهزة: `flutter build apk --release` (حجمه أكبر).

10. **ثبّته على الموبايل:** انقل الملف بكابل أو واتساب، واضغط عليه، واسمح بـ«تثبيت من مصدر غير معروف».

## فتح المشروع في Android Studio

`File` ثم `Open` ثم اختار فولدر المشروع (اللي فيه `pubspec.yaml`)، استنى الـindexing يخلص،
وبعدها زرار ▶ الأخضر بيشغّل التطبيق على المحاكي أو الموبايل.

## لو حصل خطأ

- **`Android license status unknown`**: شغّل `flutter doctor --android-licenses` تاني.
- **خطأ في Gradle بيذكر Java**: اتأكد إن `Gradle JDK` = 17.
- **`cmdline-tools component is missing`**: ثبّتها من SDK Tools في SDK Manager.
- **البناء واقف عند `Running Gradle task`**: أول مرة بس، سيبه 10–20 دقيقة.

## معاينة سريعة من غير أندرويد (اختياري)

لو عايز تشوف الواجهة قبل ما تجهّز Android Studio:

```bash
flutter run -d chrome
```

نفس كود Flutter بيشتغل في المتصفح. التنزيل الحقيقي مش هيشتغل هناك (المحرك أندرويدي)،
بس الشكل والتنقل بيبانوا.

## لو بناء الـAPK وقف عند مكتبة التنزيل

`android/app/build.gradle.kts` فيه سطرين:

```kotlin
implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")
```

لو حصل خطأ في تحميلهم (نت أو إصدار)، علّق السطرين بـ`//` وابني تاني.
التطبيق هيشتغل بوضع العرض: الواجهة كاملة، والجودات للعرض بس، وشريط أصفر بيقول إن المحرك مش موصول.
