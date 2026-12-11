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
val hasUploadKey = keyPropsFile.exists()

// Khoá ký bản cài thử (dev): không nằm trong repo. Đọc từ
// android/dev-key.properties trên máy (không đưa lên git) hoặc biến môi
// trường GIAKY_TEST_KEYSTORE_FILE + GIAKY_TEST_STORE_PASSWORD (workflow lấy
// từ GitHub Secrets). Cách tạo khoá: docs/doi-khoa-ky-thu.md.
val devKeyProps = Properties()
val devKeyPropsFile = rootProject.file("dev-key.properties")
if (devKeyPropsFile.exists()) devKeyPropsFile.inputStream().use { devKeyProps.load(it) }
fun devKey(name: String, env: String): String? =
    devKeyProps.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: System.getenv(env)?.takeIf { it.isNotBlank() }
val devStoreFile = devKey("storeFile", "GIAKY_TEST_KEYSTORE_FILE")
val devStorePassword = devKey("storePassword", "GIAKY_TEST_STORE_PASSWORD")
val hasDevKey = devStoreFile != null && devStorePassword != null

// Bản release ký bằng khoá dev chỉ khi bật rõ ràng: biến môi trường
// GIAKY_DEV_SIGNING=1 (workflow Build Android APK dùng cho bản cài thử)
// hoặc -PgiakyDevSigning=true. Không bật mà thiếu key.properties thì
// build release dừng với lỗi rõ ràng (B-007), tránh lỡ tay đưa bản ký
// khoá dev lên Google Play.
val allowDevRelease = System.getenv("GIAKY_DEV_SIGNING") == "1" ||
    project.findProperty("giakyDevSigning")?.toString() == "true"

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

    // Khoá dev: APK cài thử nào cũng cùng SHA-1 (đăng nhập Google qua Firebase).
    // Bản lên Google Play ký bằng khoá upload riêng, khai trong
    // android/key.properties (không đưa lên git). Chưa có file đó thì
    // bản release chỉ ký bằng khoá dev khi bật allowDevRelease (xem trên).
    signingConfigs {
        if (hasDevKey) {
            create("dev") {
                storeFile = rootProject.file(devStoreFile!!)
                storePassword = devStorePassword
                keyAlias = devKey("keyAlias", "GIAKY_TEST_KEY_ALIAS") ?: "giaky-test"
                keyPassword = devKey("keyPassword", "GIAKY_TEST_KEY_PASSWORD")
                    ?: devStorePassword
            }
        }
        if (hasUploadKey) {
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
            // Chưa có khoá dev trên máy thì dùng khoá debug mặc định của
            // Android (chạy được, nhưng đăng nhập Google cần SHA-1 của nó).
            if (hasDevKey) signingConfig = signingConfigs.getByName("dev")
        }
        release {
            signingConfig = when {
                hasUploadKey -> signingConfigs.getByName("upload")
                allowDevRelease && hasDevKey -> signingConfigs.getByName("dev")
                else -> null
            }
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

// Chặn build release (APK và AAB) khi chưa có khoá upload mà cũng không bật
// khoá dev, thay vì âm thầm ký bằng khoá dev hoặc ra bản chưa ký.
gradle.taskGraph.whenReady {
    val buildsRelease = allTasks.any {
        it.path == ":app:assembleRelease" || it.path == ":app:bundleRelease"
    }
    if (buildsRelease && !hasUploadKey && !allowDevRelease) {
        throw GradleException(
            "Thiếu mobile/android/key.properties (khoá upload Google Play), " +
                "xem docs/phat-hanh-google-play.md, Việc 1. " +
                "Chỉ cần bản cài thử ký bằng khoá dev thì chạy với " +
                "GIAKY_DEV_SIGNING=1. / Missing key.properties for the release " +
                "upload key; set GIAKY_DEV_SIGNING=1 for a dev-signed test build."
        )
    }
    if (buildsRelease && !hasUploadKey && allowDevRelease && !hasDevKey) {
        throw GradleException(
            "Thiếu khoá ký bản cài thử: tạo mobile/android/dev-key.properties " +
                "hoặc đặt GIAKY_TEST_KEYSTORE_FILE và GIAKY_TEST_STORE_PASSWORD, " +
                "xem docs/doi-khoa-ky-thu.md. / Missing the test signing key, " +
                "see docs/doi-khoa-ky-thu.md."
        )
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
