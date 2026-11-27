import java.security.MessageDigest
import java.util.HexFormat

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.ppxh123.remember"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.ppxh123.remember"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// The bundled plugin's Windows downloader hashes its checksum file instead of
// comparing the archive. Check the pinned libsodium archive before packaging.
val sodiumArchive = project(":sodium_libs").layout.projectDirectory
    .file("libsodium/libsodium-1.0.20-android.zip")
val verifySodiumArchive by tasks.registering {
    dependsOn(":sodium_libs:downloadLibsodium")
    inputs.file(sodiumArchive)
    doLast {
        val digest = MessageDigest.getInstance("SHA-512")
        sodiumArchive.asFile.inputStream().buffered().use { input ->
            val buffer = ByteArray(8192)
            var count = input.read(buffer)
            while (count >= 0) {
                digest.update(buffer, 0, count)
                count = input.read(buffer)
            }
        }
        val expected = "caa1903f9dd890e0ac1e38e32e697932b2dfa2db96c03f4ddb681ff066c73949d676" +
            "86d671769de5421368beaf0e7ad60fe178f37d11bed491dbb24d7b7760f9"
        check(HexFormat.of().formatHex(digest.digest()) == expected) {
            "The libsodium Android archive does not match the pinned SHA-512 checksum."
        }
    }
}
tasks.named("preBuild") {
    dependsOn(verifySodiumArchive)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
