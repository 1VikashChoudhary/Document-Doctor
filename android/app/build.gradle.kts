plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.vikashapps.documentdoctor"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.vikashapps.documentdoctor"
        minSdk = 24
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Preserve `app-*.apk` / `app-*.aab` for Flutter CLI discovery while also writing branded `DocumentDoctor-*` artifacts.
gradle.projectsEvaluated {
    val buildDirFile = layout.buildDirectory.get().asFile
    tasks.matching { it.name.startsWith("assemble") }.configureEach {
        doLast {
            val flutterApkDir = File(buildDirFile, "outputs/flutter-apk")
            if (flutterApkDir.exists()) {
                flutterApkDir.listFiles()
                    ?.filter { it.isFile && it.name.startsWith("app-") && it.name.endsWith(".apk") }
                    ?.forEach { apk ->
                        val brandedName = "DocumentDoctor-" + apk.name.removePrefix("app-")
                        apk.copyTo(File(flutterApkDir, brandedName), overwrite = true)
                    }
            }
        }
    }
    tasks.matching { it.name.startsWith("bundle") }.configureEach {
        doLast {
            val bundleRoot = File(buildDirFile, "outputs/bundle")
            if (bundleRoot.exists()) {
                bundleRoot.walkTopDown()
                    .filter { it.isFile && it.name.startsWith("app-") && it.name.endsWith(".aab") }
                    .forEach { aab ->
                        val brandedName = "DocumentDoctor-" + aab.name.removePrefix("app-")
                        aab.copyTo(File(aab.parentFile, brandedName), overwrite = true)
                    }
            }
        }
    }
}
