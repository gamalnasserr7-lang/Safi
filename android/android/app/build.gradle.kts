plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.safi.safi_app"
    compileSdk = flutter.compileSdkVersion
    // مفيش كود native هنا (المكتبة بتشحن .so جاهزة)، فبنشيل ndkVersion عشان
    // البناء ماينزّلش NDK بحجم كبير على كل تشغيل.

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.safi.safi_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // المكتبة نفسها بتطلب 24، وده نفس الافتراضي في Flutter 3.50، بس بنثبّته
        // صريح عشان لو نسخة Flutter اتغيّرت مايحصلش تعارض في الـmanifest.
        minSdk = 24
        // youtubedl-android بيحزم Python وyt-dlp لكل معمارية.
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    // المكتبة بتفك ضغط libpython من جوّه الـAPK، فلازم المكتبات تتستخرج على
    // القرص وقت التثبيت (نفس معنى android:extractNativeLibs="true").
    packaging {
        jniLibs {
            useLegacyPackaging = true
            // مكتبة المحرك بتشحن .so لكل المعماريات، وده اللي بيخلي الـAPK كبير.
            // موبايلات أندرويد الحديثة كلها arm64، فبنشيل الباقي من الحزمة.
            excludes += listOf("lib/armeabi-v7a/**", "lib/x86_64/**", "lib/x86/**")
        }
    }

    buildTypes {
        release {
            // R8 بيشيل ويعيد تسمية كلاسات المكتبة، والمكتبة بتنادي بعضها بالاسم
            // وقت التشغيل، فالتنزيل كان بيفشل بـNoClassDefFoundError.
            isMinifyEnabled = false
            isShrinkResources = false
            // التوقيع بمفتاح الـdebug مقصود في هذه النسخة: بيخلي الـAPK الناتج
            // قابل للتثبيت على أي جهاز مباشرة من GitHub Actions.
            // لما يبقى فيه مفتاح إصدار خاص، بنستبدل السطر ده بـsigningConfigs.release.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    // FileProvider بيجي من androidx.core، وبنصرّح بيه بدل ما نتّكل على إن
    // Flutter بيجيبه معاه.
    implementation("androidx.core:core-ktx:1.13.1")

    // محرك التنزيل: yt-dlp + Python داخل المكتبة (GPL-3.0).
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")

    // تستات JVM على المنطق الصافي بس (بدون أندرويد ولا جهاز):
    // SafeReplace اللي بيحمي الفيديو الأصلي وقت دمج الترجمة، وحساب
    // ميزانيات الفحص. JUnit لوحده كفاية، مفيش Robolectric.
    testImplementation("junit:junit:4.13.2")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
