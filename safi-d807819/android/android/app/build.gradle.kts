plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/// مجلد المكتبات المحضّرة (اللي جوّاه مجلد arm64-v8a)، بنفس المسار اللي
/// بيتحط في jniLibs تحت. الاسم من غير نقطة: المجلدات المخفية بتتخطاها
/// بعض أدوات الـglob، وساعتها الـAPK بيطلع من غير مكتبات بلا أي خطأ.
val stagedNativeLibsDir: File = file("../staged-ffmpeg-jnilibs")
val stagedAbiDir: File = File(stagedNativeLibsDir, "arm64-v8a")

/// حارس وقت البناء: لو التحضير ماتشغّلش (أو المسار غلط)، البناء يقف في
/// ثانية برسالة فيها المسار المطلق، بدل ما يكمل تلات دقايق ويطلع APK من
/// غير مكتبات ffmpeg ويفشل في فحص بعد البناء.
val checkStagedNativeLibs by tasks.registering {
    val abiDir = stagedAbiDir
    doLast {
        // الشرط على مجلد الـABI بالظبط: ملفات مسطحة في المجلد الأب مش
        // هتتحزم، والفحص القديم كان بيعدّها ويقول تمام.
        val libs = abiDir.listFiles()?.filter { it.isFile && it.name.endsWith(".so") } ?: emptyList()
        if (!abiDir.isDirectory || libs.isEmpty()) {
            throw GradleException(
                "مجلد مكتبات ffmpeg المحضّرة فاضي أو مش موجود: " +
                    abiDir.absolutePath +
                    " — لازم يكون فيه ملفات .so، وشغّل " +
                    "scripts/stage_ffmpeg_jnilibs.py قبل البناء.",
            )
        }
        logger.lifecycle(
            "staged native libs: " + abiDir.absolutePath + " (" + libs.size + " .so files)",
        )
        libs.sortedBy { it.name }.take(5).forEach {
            logger.lifecycle("  " + abiDir.toPath().relativize(it.toPath()))
        }
    }
}

/// تشخيص لخطوة الدمج: لو الـAPK طلع من غير مكتبات، اللوج بيقول الـsrcDir
/// اللي AGP قراه وكام .so شافه تحته — بدل ما نفكّر إن المكتبات مش موجودة.
tasks.matching { it.name == "mergeReleaseNativeLibs" }.configureEach {
    val dir = stagedNativeLibsDir
    val abiDir = stagedAbiDir
    val buildDir = layout.buildDirectory
    doLast {
        // التأكيد على مخرَج الدمج نفسه: الملفات اللي AGP شافها وحطها، مش
        // وجودها على القرص. القايمة بتيجي من manifest.txt اللي التحضير
        // كتبه، فأي اسم اتحضّر وماتحزمش بيفشل هنا في ثواني.
        val manifest = File(dir, "manifest.txt")
        if (!manifest.isFile) {
            throw GradleException(
                "manifest.txt مش موجود في " + dir.absolutePath +
                    " — خطوة تحضير المكتبات ماشتغلتش قبل البناء.",
            )
        }
        val expected: Set<String> = manifest.readLines()
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .toSet()
        if (expected.isEmpty()) {
            throw GradleException("manifest.txt فاضي: " + manifest.absolutePath)
        }
        // المخرَج اللي الـtask نفسه بيعتبره مخرَجه، مش مسار مكتوب بالإيد:
        // لو AGP غيّر الشكل، المقارنة بتفضل على نفس الحاجة اللي بتتحزم.
        val mergedDirs = outputs.files.files.filter { it.isDirectory }
        val merged = mergedDirs
            .flatMap { root ->
                root.walkTopDown()
                    .filter { it.isFile && it.name.endsWith(".so") && it.parentFile?.name == "arm64-v8a" }
                    .map { it.name }
                    .toList()
            }
            .toSet()
        val missing = (expected - merged).sorted()
        if (missing.isNotEmpty()) {
            throw GradleException(
                "الدمج ماحطّش " + missing.size + " من " + expected.size + " مكتبة (" +
                    abiDir.absolutePath + " → " + mergedDirs.joinToString(", ") + "). " +
                    "الناقص (أول 10): " + missing.take(10).joinToString(", "),
            )
        }
        logger.lifecycle(
            "merged native libs: " + merged.size + " arm64 in " + mergedDirs.size +
                " merge output dir(s), " + expected.size + " expected from " + manifest.name,
        )
    }
    doFirst {
        logger.lifecycle("mergeNativeLibs srcDir: " + dir.absolutePath)
        if (dir.isDirectory) {
            val found = dir.walkTopDown()
                .maxDepth(3)
                .filter { it.isFile && it.name.endsWith(".so") }
                .toList()
            logger.lifecycle("  .so files within 3 levels: " + found.size)
            found.sortedBy { it.name }.take(5).forEach {
                logger.lifecycle("  " + dir.toPath().relativize(it.toPath()))
            }
        } else {
            logger.lifecycle("  MISSING: " + dir.absolutePath)
        }
    }
}

android {
    namespace = "com.safi.safi_app"
    compileSdk = flutter.compileSdkVersion
    // مفيش كود native هنا (المكتبة بتشحن .so جاهزة)، فمابنحدّدش ndkVersion
    // افتراضيًا عشان البناء ماينزّلش NDK بحجم كبير على كل تشغيل. لكن الـCI
    // بيسطّب NDK صريح عشان يبني WebP بـ16 ك.ب، وبيقوله هنا: من غير التثبيت
    // ده Gradle بيستعمل نسخته هو، واللي بيبني المكتبات مش هو اللي بيحزّمها.
    // AGP الحديث بيتجاهل ANDROID_NDK_HOME، فالنسخة بتتحدد من ndkVersion.
    // بنقراها من البيئة اللي الـworkflow عيّنها، وبنسقط على r28 لو مش موجودة.
    // ممنوع نحدد ndkPath مع ndkVersion: AGP بيرفض الاتنين مع بعض.
    ndkVersion = providers.environmentVariable("SAFI_NDK_VERSION")
        .orElse("28.2.13676358")
        .get()

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // NewPipeExtractor مبني بـJava 17 وبيستخدم واجهات أحدث من minSdk
        // بتاعنا، والـdesugaring هو اللي بيخلّيها تشتغل على أندرويد ٧+.
        isCoreLibraryDesugaringEnabled = true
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

    // مكتبات ffmpeg المشتركة بتتحط في المجلد ده بالسكربت
    // scripts/stage_ffmpeg_jnilibs.py قبل البناء، فتتحزم في lib/arm64-v8a
    // وتتفك جنب libffmpeg.so في nativeLibraryDir. من غيرها الـexec بيفشل بـ
    // CANNOT LINK EXECUTABLE لأن اللينكر مش بيقبل مسارات من بيانات التطبيق.
    // مسار ثابت (نص) مش Provider: الـSourceSet API بيرفض Provider، لأن
    // Android Studio مش قادر يعرف إن كان بيشاور على مجلد مولّد ولا ثابت.
    // المجلد بيتكتب بالسكربت قبل البناء، و"build" نسبي لمجلد الموديول.
    // المجلد بره build عن قصد: flutter clean وgradle clean بيمسحوا build،
    // والمكتبات دي بتتحضّر قبل البناء. "../" نسبي لمجلد الموديول
    // (android/android/app)، يعني android/android/staged-ffmpeg-jnilibs —
    // نفس المجلد اللي scripts/stage_ffmpeg_jnilibs.py بيكتب فيه، ونفس اللي
    // خطوة الـCI بتطبعه وتتأكد منه.
    sourceSets.getByName("main").jniLibs.srcDir(stagedNativeLibsDir.absolutePath)
    // AGP بيحزم من jniLibs الملفات اللي بتخلص بـ`.so` بس، ومكتبات ffmpeg
    // أسماؤها بالـSONAME (`libavcodec.so.61`) — والاسم ده بالظبط اللي اللينكر
    // بيدوّر عليه. الفلتر هنا بيسمح بكل الملفات، ومهما حصل الـAPK بيتفحص بعد
    // التوقيع ويتأكد إن المكتبات جوّه.
    // ملاحظة: AGP بيحزم من jniLibs الملفات اللي بتطابق `**/*.so` بس (ده جوّه
    // MergeNativeLibsTask)، فالسكربت بيكتب المكتبات بأسماء بتخلص بـ`.so`
    // (`libavcodec61.so`) وبيصلّح DT_NEEDED جواها وفي الملفات التنفيذية.

    buildTypes {
        release {
            // R8 بيشيل ويعيد تسمية كلاسات المكتبة، والمكتبة بتنادي بعضها بالاسم
            // وقت التشغيل، فالتنزيل كان بيفشل بـNoClassDefFoundError.
            isMinifyEnabled = false
            isShrinkResources = false
            // القواعد موجودة من دلوقتي: يوم ما التصغير يتشغّل، media3
            // وyt-dlp والإضافة بيفضلوا محفوظين بدل ما يفشلوا وقت التشغيل.
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
    // جلسة الوسائط: أزرار شاشة القفل، وإن النظام يعرف إن فيه تشغيل شغّال
    // وقت قفل الشاشة بدل ما يجمّد العملية.
    implementation("androidx.media:media:1.7.0")

    // media3 (ExoPlayer): PlaybackService بيعمل import لـandroidx.media3
    // مباشرة. النسخة اللي بتيجي من video_player_android بتبقى
    // implementation عندها، يعني موجودة وقت التشغيل ومش على classpath
    // الكومبايل بتاع الموديول ده — فالبناء الحقيقي كان هيفشل بـunresolved
    // reference رغم إن فحص kotlinc المحلي بينجح (هو بيحط الجار على الـCP).
    // النسخة مثبّتة على نفس اللي video_player_android 2.13.0 بيستعملها.
    implementation("androidx.media3:media3-exoplayer:1.9.2")

    // محرك التنزيل: yt-dlp + Python داخل المكتبة (GPL-3.0).
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")

    // فحص يوتيوب بجافا خالص، من غير بايثون: NewPipeExtractor بيقرأ صفحة
    // الفيديو بنفسه. (GPL-3.0، زي محرك yt-dlp اللي في المشروع أصلًا.)
    implementation("com.github.TeamNewPipe:NewPipeExtractor:v0.27.2")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.4")

    // تستات JVM على المنطق الصافي بس (بدون أندرويد ولا جهاز):
    // SafeReplace اللي بيحمي الفيديو الأصلي وقت دمج الترجمة، وحساب
    // ميزانيات الفحص. JUnit لوحده كفاية، مفيش Robolectric.
    testImplementation("junit:junit:4.13.2")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        // NewPipeExtractor اللي على JitPack اتبنى بـKotlin 2.5، والكومبايلر
        // هنا 2.4.20. الفحص بيقرا الـmetadata ويرفضها؛ الـAPI المستخدم
        // (Java في الأساس) مابيتغيّرش، فبنتخطى فحص النسخة بدل ما نرفع
        // إصدار Kotlin في المشروع كله.
        freeCompilerArgs.add("-Xskip-metadata-version-check")
    }
}

flutter {
    source = "../.."
}

// preBuild موجود في AGP وبيتنادى قبل أي تجميع؛ ربط الحارس بيه معناه إن أي
// بناء أندرويد بيتأكد الأول إن المكتبات المحضّرة في مكانها.
tasks.matching { it.name == "preBuild" }.configureEach {
    dependsOn(checkStagedNativeLibs)
}
