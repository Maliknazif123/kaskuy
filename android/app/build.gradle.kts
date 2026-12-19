import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kunci rilis dibaca dari android/key.properties (tidak ikut ke Git).
// Lihat docs/RILIS.md.
val kunciRilis = Properties()
val fileKunci = rootProject.file("key.properties")
if (fileKunci.exists()) {
    kunciRilis.load(FileInputStream(fileKunci))
}

android {
    namespace = "id.kasin.app"
    // flutter_local_notifications butuh compileSdk 37.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Dibutuhkan flutter_local_notifications (notifikasi terjadwal).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "id.kaskuy.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (fileKunci.exists()) {
                keyAlias = kunciRilis["keyAlias"] as String
                keyPassword = kunciRilis["keyPassword"] as String
                storeFile = file(kunciRilis["storeFile"] as String)
                storePassword = kunciRilis["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Pakai kunci rilis kalau key.properties ada, kalau belum pakai kunci debug
            // supaya `flutter run --release` tetap jalan.
            signingConfig = if (fileKunci.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
