import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key, kept outside the repo: $ATHENS_TRANSIT_KEY_PROPERTIES (CI) or
// ~/.config/athens-transit-app/key.properties. Without it, release builds use the debug key.
val keyProps = Properties().apply {
    val path = System.getenv("ATHENS_TRANSIT_KEY_PROPERTIES")
        ?: "${System.getProperty("user.home")}/.config/athens-transit-app/key.properties"
    val f = file(path)
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "gr.staseis.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "gr.staseis.app"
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
        manifestPlaceholders["appLabel"] = "@string/app_name"
    }

    signingConfigs {
        if (keyProps.containsKey("storeFile")) {
            create("release") {
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            // -P staging=true (.github/workflows/staging.yml): a build of main that installs next to
            // the released app.
            if (project.findProperty("staging") == "true") {
                applicationIdSuffix = ".dev"
                versionNameSuffix = "-dev"
                manifestPlaceholders["appLabel"] = "Στάσεις dev"
            }
        }
    }
}

// `flutter build` writes GeneratedPluginRegistrant.java (git-ignored), but not with --no-pub. When the
// file is missing, the build passes but no plugin registers and the app crashes at launch (1.1.5+11, +12).
tasks.matching { it.name == "minifyReleaseWithR8" }.configureEach {
    doLast {
        val registrant = "Lio/flutter/plugins/GeneratedPluginRegistrant;"
        val dex = outputs.files.asFileTree.filter { it.extension == "dex" }
        if (dex.none { registrant in it.readText(Charsets.ISO_8859_1) }) {
            throw GradleException(
                "GeneratedPluginRegistrant is not in the release build: the app would crash at launch. " +
                    "Build with `flutter build` without --no-pub; do not delete GeneratedPluginRegistrant.java.",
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // The favourites for the Wear OS app (MainActivity.kt): the Wearable Data Layer.
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    // The launch update prompt (MainActivity.kt): Play In-App Updates.
    implementation("com.google.android.play:app-update:2.1.0")
    testImplementation("junit:junit:4.13.2")
}
