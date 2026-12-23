import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun signingProp(key: String, vararg legacyKeys: String): String? {
    val envVal = System.getenv(key)?.trim()
    if (!envVal.isNullOrEmpty()) return envVal
    val propVal = keystoreProperties.getProperty(key)?.trim()
    if (!propVal.isNullOrEmpty()) return propVal
    for (legacy in legacyKeys) {
        val legacyVal = keystoreProperties.getProperty(legacy)?.trim()
        if (!legacyVal.isNullOrEmpty()) return legacyVal
    }
    return null
}

val releaseKeystorePath = signingProp("KEYSTORE_PATH", "storeFile")
val releaseKeystorePassword = signingProp("KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias = signingProp("KEY_ALIAS", "keyAlias")
val releaseKeyPassword = signingProp("KEY_PASSWORD", "keyPassword")

val releaseStoreFile = releaseKeystorePath?.let { path ->
    val direct = file(path)
    if (direct.exists()) direct else rootProject.file(path)
}

val hasReleaseSigning = releaseStoreFile != null &&
    releaseStoreFile.exists() &&
    !releaseKeystorePassword.isNullOrEmpty() &&
    !releaseKeyAlias.isNullOrEmpty() &&
    !releaseKeyPassword.isNullOrEmpty()

val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    FileInputStream(localPropertiesFile).use { localProperties.load(it) }
}

fun resolveAndroidGoogleOAuthScheme(): String {
    val rawClientId = listOf(
        System.getenv("GOOGLE_DRIVE_CLIENT_ID_ANDROID"),
        project.findProperty("GOOGLE_DRIVE_CLIENT_ID_ANDROID")?.toString(),
        localProperties.getProperty("GOOGLE_DRIVE_CLIENT_ID_ANDROID"),
    ).firstOrNull { !it.isNullOrBlank() }?.trim()

    val suffix = ".apps.googleusercontent.com"
    if (rawClientId != null &&
        rawClientId.lowercase().endsWith(suffix) &&
        rawClientId.length > suffix.length
    ) {
        val prefix = rawClientId.substring(0, rawClientId.length - suffix.length)
        val candidate = "com.googleusercontent.apps.$prefix"
        if (!candidate.contains('_') && Regex("^[a-zA-Z][a-zA-Z0-9+.-]*$").matches(candidate)) {
            return candidate
        }
    }
    return "universal-emu-oauth"
}

val googleOAuthRedirectScheme = resolveAndroidGoogleOAuthScheme()

android {
    namespace = "io.github.wanderssonalves.universal_emu"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.wanderssonalves.universal_emu"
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
        manifestPlaceholders["googleOAuthRedirectScheme"] = googleOAuthRedirectScheme
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseKeystorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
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

dependencies {
    implementation("androidx.activity:activity-ktx:1.9.3")
    implementation("androidx.fragment:fragment-ktx:1.8.5")
    implementation("com.google.android.gms:play-services-auth:21.3.0")
}

flutter {
    source = "../.."
}
