import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key (docs/android-release.md). No Play Store: every APK must be signed with the
// same key, or Android refuses to install it over the previous version. Read from
// android/key.properties (never committed) or from VIXEO_KEYSTORE_* environment variables (CI).
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) FileInputStream(file).use { load(it) }
}

fun signingValue(property: String, variable: String): String? =
    keyProperties.getProperty(property) ?: System.getenv(variable)

val releaseStoreFile = signingValue("storeFile", "VIXEO_KEYSTORE_PATH")

// Push notifications (Firebase Cloud Messaging, docs/android-release.md): the values of the
// Firebase project's Android app, from the FIREBASE_* environment variables (CI secrets) or
// android/key.properties, written as the resources Firebase reads at startup (what the
// google-services plugin would generate). Without them, the app receives no notification.
val firebaseResources = mapOf(
    "google_app_id" to "FIREBASE_APP_ID",
    "google_api_key" to "FIREBASE_API_KEY",
    "gcm_defaultSenderId" to "FIREBASE_SENDER_ID",
    "project_id" to "FIREBASE_PROJECT_ID",
).mapNotNull { (resource, variable) ->
    (keyProperties.getProperty(variable) ?: System.getenv(variable))?.takeIf { it.isNotBlank() }?.let { resource to it }
}

android {
    namespace = "app.vixeo.vixeo"
    // flutter_local_notifications 23 is compiled against Android 17 (API 37): the app too.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications (push received while the app is open) needs the newer Java
        // APIs on older Android versions.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.vixeo.vixeo"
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
        firebaseResources.forEach { (name, value) -> resValue("string", name, value) }
    }

    buildFeatures {
        resValues = true
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = signingValue("storePassword", "VIXEO_KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "VIXEO_KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "VIXEO_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

// A release APK without the release key would be impossible to update: stop the build instead.
gradle.taskGraph.whenReady {
    val releaseTask = allTasks.any { task ->
        task.project == project && task.name.contains("Release") &&
            (task.name.startsWith("assemble") || task.name.startsWith("bundle") || task.name.startsWith("package"))
    }
    if (releaseTask && releaseStoreFile == null) {
        throw GradleException(
            "Clé de release absente : créez android/key.properties ou les variables VIXEO_KEYSTORE_* " +
                "(voir docs/android-release.md)."
        )
    }
}

dependencies {
    // FileProvider: hands the downloaded APK to Android's installer (MainActivity).
    implementation("androidx.core:core-ktx:1.13.1")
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
