# صافي — دليل التشغيل

فولدر واحد فيه النسختين: `desktop/` (ويندوز) و`android/` (أندرويد).
القسم الأول للناس اللي عايزة تستخدم التطبيق، والتاني للي عايز يعدّل الكود.

---

## ١) استخدام التطبيق — من غير تثبيت أي حاجة

التطبيق بيجيب معاه yt-dlp وffmpeg وdeno جوّه الملف بتاعه.
يعني **مش محتاج Node ولا yt-dlp ولا ffmpeg على الجهاز**.

1. افتح صفحة **Releases** في الريبو، ونزّل ملفين:
   - `Safi-Setup-0.1.0.exe` — مثبّت ويندوز.
     أو `Safi-Portable-0.1.0.exe` لو عايز تشغّله من غير تثبيت.
   - `app-release.apk` — أندرويد.
2. **ويندوز:** شغّل الـexe، اضغط Next ثم Install. خلاص.
   لو طلع تحذير أزرق من SmartScreen: **More info** ثم **Run anyway**.
   ده لأن الملف مش موقّع بشهادة مدفوعة، مش لأن فيه مشكلة.
3. **أندرويد:** انقل الـAPK للموبايل، اضغط عليه، واسمح بالتثبيت من مصدر غير معروف.
4. لو صفحة Releases فاضية: افتح تبويب **Actions**، اختار آخر تشغيل أخضر،
   ونزّل `safi-windows` و`safi-apk-full` من تحت **Artifacts**.
   لو لقيت `safi-apk-ui-only` بدل `full`، معناها إن محرك التنزيل فشل في البناء
   فالأتوميشن بنى نسخة واجهة بس عشان يبقى عندك ملف يتثبّت — والتطبيق بيقول كده.

**أكتر حاجة بتوقف الناس:** تحذير SmartScreen في ويندوز، والسماح بالتثبيت من مصدر
غير معروف في أندرويد. الاتنين طبيعيين وبيتحلّوا زي ما فوق.

**لو يوتيوب رفض التنزيل** وقال «تأكد إنك مش بوت»: ده من الشبكة أو الـIP نفسه،
مش من التطبيق. جرّب شبكة تانية أو استنى شوية.

---

## ٢) تعديل الكود وبنائه

المطلوب: **Node 22 أو أحدث**، وGit. وللأندرويد كمان **Flutter 3.50.4**.

### نسخة ويندوز
```
cd desktop
npm install
npm run dev        # تشغيل مع إعادة تحميل فورية
npm run dist:win   # بناء المثبّت في desktop/release
```
`npm run dist:win` بينفّذ الأول `node scripts/fetch-binaries.mjs`، وده اللي بيحمّل
`yt-dlp.exe` و`ffmpeg.exe` و`ffprobe.exe` و`deno.exe` في `desktop/resources/bin`.
الملفات دي مش موجودة في الريبو، بتتحمّل وقت البناء بس.

لو `npm install` وقف عند Electron: `node node_modules/electron/install.js`.

### نسخة أندرويد
```
cd android
flutter pub get
flutter test
flutter build apk --release
```

### الرفع على جيت هاب — مرة واحدة
1. ريبو جديد **Public**، مثلًا `safi-app`.
2. ارفع الفولدر ده كله (فيه `desktop` و`android` و`.github`). الأسهل بـGitHub Desktop:
   `Add local repository` ثم `Publish repository`.
3. تبويب **Actions** هيبني الاتنين لوحده: الـAPK والمثبّت.
4. عايز صفحة Releases فيها الملفين؟ اعمل tag:
   ```
   git tag v0.1.0
   git push origin v0.1.0
   ```

**ليه الريبو لازم يفضل Public؟** مكتبة `youtubedl-android` اللي بيستخدمها
نسخة الأندرويد ترخيصها GPL-3.0، فلازم الكود يفضل متاح للكل.

**لو البناء فشل عند `youtubedl-android`:** الـworkflow بيعمل ده لوحده: بيعلّق
السطرين اللي بيبدأوا بـ`implementation("io.github.junkfood02...")`، ويستبدل
`YtdlpPlugin.kt` بنسخة فاضية، ويبني تاني، ويسمّي الـartifact `safi-apk-ui-only`.
لو عايز تعملها بإيدك على جهازك، نفس الخطوتين في `android/android/app/build.gradle.kts`.

---

## الملفات

| المسار | إيه فيه |
| --- | --- |
| `desktop/` | نسخة ويندوز (Electron) |
| `android/` | نسخة أندرويد (Flutter) |
| `desktop/electron-builder.yml` | إعدادات المثبّت والنسخة المحمولة |
| `.github/workflows/build.yml` | اللي بيبني الاتنين على جيت هاب |
| `android/apk-steps-ar.md` | بناء الـAPK على جهازك بـAndroid Studio |
