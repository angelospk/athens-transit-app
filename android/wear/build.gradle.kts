import com.android.build.api.artifact.SingleArtifact
import javax.xml.parsers.DocumentBuilderFactory
import javax.xml.transform.TransformerFactory
import javax.xml.transform.dom.DOMSource
import javax.xml.transform.stream.StreamResult
import org.w3c.dom.Element
import java.util.Properties

// Wear OS app for Στάσεις: standalone for data (calls the backend itself), favourites synced from the
// phone over the Data Layer. Same applicationId and signing key as the phone (android/app).
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    // Screenshot tests (JVM, Robolectric): ./gradlew :wear:recordRoborazziDebug
    id("io.github.takahirom.roborazzi")
}

// versionCode: the watch uses its own range, 2_000_000 + build, so it never collides with the phone's
// codes (pubspec build numbers, < 2_000_000) in the same Play listing. Bump wearBuild per release, or
// pass -P wearBuild=N.
val wearBuild = (project.findProperty("wearBuild") as String?)?.toIntOrNull() ?: 1
val wearVersionName = (project.findProperty("wearVersionName") as String?) ?: "0.3.0"

// Release signing is supplied by CI or by the same private local file as the phone app.
// Without it, release builds stay unsigned and are suitable only for local development.
val keyProps = Properties().apply {
    val path = System.getenv("ATHENS_TRANSIT_KEY_PROPERTIES")
        ?: "${System.getProperty("user.home")}/.config/athens-transit-app/key.properties"
    val f = file(path)
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "gr.staseis.app.wear"
    compileSdk = 37

    defaultConfig {
        applicationId = "gr.staseis.app"
        minSdk = 30
        targetSdk = 36
        versionCode = 2_000_000 + wearBuild
        // Tracks the phone app's version (pubspec.yaml `version:` without the build number); bump together.
        versionName = wearVersionName
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    if (keyProps.containsKey("storeFile")) {
        signingConfigs {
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
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release")
            // The release is signed outside the repo (upload key on the build machine / CI), with the
            // same key as the phone so the Data Layer pairs them. Without keyProps this remains unsigned.
            // -P staging=true: same switch as the phone, so the dev watch app pairs with the dev phone app.
            if (project.findProperty("staging") == "true") {
                applicationIdSuffix = ".dev"
                versionNameSuffix = "-dev"
            }
        }
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
        unitTests.isIncludeAndroidResources = true
        unitTests.all { it.maxHeapSize = "4g" }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.08.00")
    implementation(composeBom)
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.wear.compose:compose-material3:1.7.2")
    implementation("androidx.wear.compose:compose-foundation:1.7.2")
    implementation("androidx.wear.compose:compose-navigation:1.7.2")
    // Search: the system keyboard / voice input (RemoteInput).
    implementation("androidx.wear:wear-input:1.2.0")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.11.1")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.11.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.11.0")
    implementation("com.google.android.gms:play-services-wearable:20.0.1")
    implementation("com.google.android.gms:play-services-location:21.4.0")
    implementation("androidx.wear.tiles:tiles:1.6.2")
    implementation("androidx.wear.protolayout:protolayout:1.4.2")
    implementation("androidx.wear.protolayout:protolayout-expression:1.4.2")
    implementation("androidx.wear.protolayout:protolayout-material3:1.4.2")
    implementation("androidx.wear.watchface:watchface-complications-data-source-ktx:1.3.0")
    implementation("androidx.work:work-runtime-ktx:2.12.0")
    implementation("androidx.concurrent:concurrent-futures-ktx:1.3.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20261213")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation(composeBom)
    testImplementation("androidx.compose.ui:ui-test-junit4")
    // Renders the tile in the screenshot tests; its resources must be merged, so debug only (not release).
    debugImplementation("androidx.wear.tiles:tiles-renderer:1.6.2")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.82.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.82.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-junit-rule:1.82.0")
}

roborazzi {
    outputDir.set(file("src/test/screenshots"))
}

// Unit tests merge the app manifest without the library declarations. Apply exclusions
// to the actual merged APK/bundle manifest, where the component names are resolved.
@CacheableTask
abstract class WearManifest : DefaultTask() {
    @get:InputFile @get:PathSensitive(PathSensitivity.NONE)
    abstract val source: RegularFileProperty
    @get:OutputFile abstract val output: RegularFileProperty

    @TaskAction
    fun filterComponents() {
        val document = DocumentBuilderFactory.newNSInstance().newDocumentBuilder().parse(source.get().asFile)
        val exclusions = mapOf(
            "uses-permission" to setOf("android.permission.RECEIVE_BOOT_COMPLETED", "android.permission.FOREGROUND_SERVICE"),
            "service" to setOf("androidx.work.impl.foreground.SystemForegroundService"),
            "receiver" to setOf("androidx.work.impl.diagnostics.DiagnosticsReceiver", "androidx.profileinstaller.ProfileInstallReceiver"),
        )
        for ((tag, names) in exclusions) {
            val nodes = document.getElementsByTagName(tag)
            for (i in nodes.length - 1 downTo 0) {
                val node = nodes.item(i) as Element
                if (node.getAttributeNS("http://schemas.android.com/apk/res/android", "name") in names) {
                    node.parentNode.removeChild(node)
                }
            }
        }
        TransformerFactory.newInstance().newTransformer().transform(DOMSource(document), StreamResult(output.get().asFile))
    }
}

androidComponents.onVariants { variant ->
    val filter = tasks.register<WearManifest>("filter${variant.name.replaceFirstChar { it.uppercase() }}WearManifest")
    variant.artifacts.use(filter).wiredWithFiles(WearManifest::source, WearManifest::output)
        .toTransform(SingleArtifact.MERGED_MANIFEST)
}
