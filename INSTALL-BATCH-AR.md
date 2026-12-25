# دفعة: مفتاح توقيع ثابت + كل زرار بيعمل حاجة

الملفات كلها في مساراتها جوه الريبو. من جوّه الكلون:

```bash
unzip -o ~/Downloads/safi-buttons.zip -d .
git status
git add .github/workflows/build.yml android/pubspec.yaml android/pubspec.lock android/lib
git commit -m "fix: fixed debug key for in-place updates, and make the tabs, chips and settings work"
git push
```

## الملفات

| الملف | إيه اللي فيه |
| --- | --- |
| `.github/workflows/build.yml` | خطوة بتحط مفتاح debug ثابت قبل البناء (base64 جوّه الملف) |
| `android/pubspec.yaml` + `pubspec.lock` | إضافة `url_launcher` |
| `android/lib/services/app_launcher.dart` | **جديد** — بيفتح رابط في تطبيق الموقع أو المتصفح |
| `android/lib/widgets/site_row.dart` | ٩ مواقع، كل واحد بيفتح تطبيقه، و«المزيد» بيفتح الإعدادات |
| `android/lib/screens/home_screen.dart` | التابات الأربعة بقت شغالة |
| `android/lib/screens/settings_screen.dart` | مجلد الحفظ، الجودة الافتراضية، مسح السجل |
| `android/lib/widgets/format_sheet.dart` | «الموسيقى» بتفتح الشيت على الصوت |
| `android/lib/app.dart` | ربط كل ده ببعضه |

## مهم تعرفه

- **هتحتاج تحذف التطبيق مرة أخيرة** قبل ما تحمّل النسخة الجديدة، لأن المفتاح القديم
  اللي اتوقّع بيه الـAPK اللي على جهازك مختلف عن المفتاح الثابت الجديد.
  بعد كده كل التحديثات هتتثبّت فوق بعضها من غير حذف.
- المفتاح ده هو مفتاح debug القياسي بتاع أندرويد (كلمة السر «android»)، مش سر،
  ومش صالح للنشر على Google Play.
