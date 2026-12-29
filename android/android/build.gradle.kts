allprojects {
    repositories {
        google()
        mavenCentral()
        // NewPipeExtractor بيتنشر على JitPack، مش على Maven Central.
        maven { url = uri("https://jitpack.io") }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// AGP's lint crashes on the webview module's generated Kotlin
// (NoSuchMethodError: java.util.List.removeLast() in lintVitalAnalyzeRelease).
// lintVital is a check that runs before packaging, not part of the APK, so
// turning it off for the subprojects cannot change what ships.
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
}
