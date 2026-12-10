import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Khoá upload Google Play (nếu có), xem ghi chú ở signingConfigs.
val keyProps = Properties()
val keyPropsFile = rootProject.file("key.properties")
if (keyPropsFile.exists()) keyPropsFile.inputStream().use { keyProps.load(it) }

android {
    namespace = "com.giaky.familyhub"
    compileSdk = 37

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.giaky.familyhub"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
        // Chỉ giữ tài nguyên ngôn ngữ Việt/Anh, bỏ ~80 ngôn ngữ thừa của SDK.
        resourceConfigurations += listOf("vi", "en")
    }

    // Khoá dev cố định: APK nào cũng cùng SHA-1 (đăng nhập Google qua Firebase).
    // Bản lên Google Play ký bằng khoá upload riêng, khai trong
    // android/key.properties (không đưa lên git). Chưa có file đó thì
    // bản release vẫn ký bằng khoá dev như trước.
    signingConfigs {
        create("dev") {
            storeFile = file("familyhub-dev.jks")
            storePassword = "familyhub-dev"
            keyAlias = "familyhub"
            keyPassword = "familyhub-dev"
        }
        if (keyPropsFile.exists()) {
            create("upload") {
                storeFile = rootProject.file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("dev")
        }
        release {
            signingConfig = signingConfigs.getByName(
                if (keyPropsFile.exists()) "upload" else "dev"
            )
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            ndk {
                abiFilters += "arm64-v8a"
            }
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Firebase config is optional: apply the plugin only when the file is present.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}
