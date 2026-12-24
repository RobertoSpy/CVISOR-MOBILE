import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingFile = rootProject.file("key.properties")
val signingValues = Properties().apply { if (signingFile.exists()) signingFile.inputStream().use { load(it) } }
fun signingValue(name: String, env: String): String? = System.getenv(env)?.takeIf { it.isNotBlank() } ?: signingValues.getProperty(name)?.takeIf { it.isNotBlank() }
val releaseStore = signingValue("storeFile", "CVISOR_ANDROID_STORE_FILE")
val releaseStorePassword = signingValue("storePassword", "CVISOR_ANDROID_STORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "CVISOR_ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "CVISOR_ANDROID_KEY_PASSWORD")
val releaseSigningReady = listOf(releaseStore, releaseStorePassword, releaseKeyAlias, releaseKeyPassword).all { it != null } && rootProject.file(releaseStore!!).isFile
if (gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) && (it.contains("assemble", ignoreCase = true) || it.contains("bundle", ignoreCase = true) || it.contains("package", ignoreCase = true)) } && !releaseSigningReady) {
    throw GradleException("Release signing is missing. Set android/key.properties or CVISOR_ANDROID_STORE_FILE/STORE_PASSWORD/KEY_ALIAS/KEY_PASSWORD. Debug keys are never used for release.")
}

android {
    namespace = "ro.cvisor.cvisor"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Keep this ID aligned with iOS and the frontend's mobile association configuration.
        applicationId = "ro.cvisor.cvisor"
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

    // An APK that is sent as a file carries its libraries compressed: about half the size. A Play bundle does not need
    // it (Play compresses the download itself) and is better without: the libraries then take no second copy on the phone.
    packaging { jniLibs { useLegacyPackaging = System.getenv("CVISOR_COMPACT_APK") == "1" } }

    signingConfigs {
        if (releaseSigningReady) create("release") {
            storeFile = rootProject.file(releaseStore!!)
            storePassword = releaseStorePassword
            keyAlias = releaseKeyAlias
            keyPassword = releaseKeyPassword
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
