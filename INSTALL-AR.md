# دفعة واحدة: مفتاح ثابت + أزرار شغالة + فحص المحرك

الملف ده فيه كل حاجة من الدفعة اللي فاتت **وزيادة** فحص المحرك.
لو كنت نزّلت `safi-buttons.zip`، مش محتاج تاني — الفولدر ده بيغطّيه.

من جوّه الكلون:

```bash
unzip -o ~/Downloads/safi-engine.zip -d .
git add .github/workflows/build.yml android/pubspec.yaml android/pubspec.lock android/lib android/android/app/src/main/kotlin
git commit -m "engine health check in settings, fixed debug key, working tabs and chips"
git push
```

## اللي اتغيّر

| الملف | إيه فيه |
| --- | --- |
| `android/android/.../YtdlpPlugin.kt` | أمر جديد `engine`: بينفّذ init على ثريد العامل ويرجّع `{ok}` أو `{ok:false, error:"Class: message"}`، كله متلفّ في Throwable |
| `android/lib/services/ytdlp_service.dart` | `engineCheck()` بترجّع حالة، وعمرها ما بترمي |
| `android/lib/app.dart` | بيفحص المحرك مرة واحدة عند البدء |
| `android/lib/screens/settings_screen.dart` | صف «محرك التنزيل»: جاهز بالأخضر أو الخطأ بالأحمر |
| `.github/workflows/build.yml` | مفتاح debug ثابت (base64) قبل البناء |
| `android/pubspec.yaml` + `.lock` | url_launcher |
| `site_row.dart` / `home_screen.dart` / `format_sheet.dart` / `app_launcher.dart` | الأزرار: المواقع، التابات، والصوت |

**مهم:** احذف التطبيق من الموبايل مرة أخيرة قبل تثبيت الـAPK الجديد،
لأن المفتاح اللي على جهازك دلوقتي مختلف عن المفتاح الثابت الجديد.
