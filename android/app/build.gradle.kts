import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.example.ritme"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.ritme"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val releaseStoreFile = run {
        val keyFile = keystoreProperties.getProperty("storeFile") ?: System.getenv("ANDROID_STORE_FILE")
        if (!keyFile.isNullOrBlank()) {
            if (file(keyFile).exists()) file(keyFile)
            else if (rootProject.file(keyFile).exists()) rootProject.file(keyFile)
            else null
        } else null
    }

    signingConfigs {
        create("release") {
            if (releaseStoreFile != null) {
                keyAlias = keystoreProperties.getProperty("keyAlias") ?: System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = keystoreProperties.getProperty("keyPassword") ?: System.getenv("ANDROID_KEY_PASSWORD")
                storeFile = releaseStoreFile
                storePassword = keystoreProperties.getProperty("storePassword") ?: System.getenv("ANDROID_STORE_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
        }
        release {
            val allowDebugReleaseSigning =
                (findProperty("luneraAllowDebugReleaseSigning")?.toString()?.toBoolean() == true) ||
                (System.getenv("LUNERA_ALLOW_DEBUG_RELEASE_SIGNING")?.toBoolean() == true)
            signingConfig = when {
                releaseStoreFile != null -> signingConfigs.getByName("release")
                allowDebugReleaseSigning -> signingConfigs.getByName("debug")
                else -> signingConfigs.getByName("release")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

gradle.taskGraph.whenReady {
    val buildingRelease = allTasks.any {
        val n = it.name
        (n.startsWith("assemble") || n.startsWith("bundle") || n.startsWith("package")) &&
            n.contains("Release")
    }
    val allowDebugReleaseSigning =
        (findProperty("luneraAllowDebugReleaseSigning")?.toString()?.toBoolean() == true) ||
        (System.getenv("LUNERA_ALLOW_DEBUG_RELEASE_SIGNING")?.toBoolean() == true)
    val keyFile = keystoreProperties.getProperty("storeFile") ?: System.getenv("ANDROID_STORE_FILE")
    val hasReleaseStore = !keyFile.isNullOrBlank() &&
        (file(keyFile).exists() || rootProject.file(keyFile).exists())
    if (buildingRelease && !hasReleaseStore && !allowDebugReleaseSigning) {
        throw GradleException(
            "Release signing keystore not configured. Provide android/key.properties or ANDROID_STORE_FILE/ANDROID_KEY_* env vars (or set LUNERA_ALLOW_DEBUG_RELEASE_SIGNING=true for local unsigned testing)."
        )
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
