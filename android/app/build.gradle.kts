import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Assinatura de release. android/key.properties não vai para o git.
// Sem ele, um build local usa a chave de debug e avisa. No CI,
// REQUIRE_RELEASE_SIGNING=true faz o build falhar em vez de publicar essa chave.
// Imports no topo: o compilador do Gradle não resolve java.util / java.io
// escritos por extenso neste script.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

fun keystoreProperty(name: String): String {
    val value = keystoreProperties.getProperty(name)
    if (value.isNullOrEmpty()) {
        throw org.gradle.api.GradleException(
            "android/key.properties está incompleto: falta '$name'.",
        )
    }
    return value
}

val releaseStoreFile = if (hasReleaseKeystore) {
    val storePath = keystoreProperty("storeFile")
    // Absoluto, ou relativo a android/app/ (módulo deste build).
    val store = file(storePath)
    if (!store.exists()) {
        throw org.gradle.api.GradleException(
            "Keystore não encontrado em '$storePath' " +
                "(caminho absoluto, ou relativo a android/app/).",
        )
    }
    store
} else {
    null
}

val requireReleaseSigning = System.getenv("REQUIRE_RELEASE_SIGNING") == "true"
if (!hasReleaseKeystore) {
    if (requireReleaseSigning) {
        throw org.gradle.api.GradleException(
            "REQUIRE_RELEASE_SIGNING=true, mas android/key.properties não existe. " +
                "O CI não pode gerar um APK assinado com a chave de debug. " +
                "Configure os segredos ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, " +
                "ANDROID_KEY_PASSWORD e ANDROID_KEY_ALIAS (veja o README).",
        )
    }
    logger.warn(
        "AVISO: sem android/key.properties, o APK de release será assinado com a chave de debug. " +
            "Não publique esse APK: a chave muda entre máquinas e o Android não atualiza por cima. " +
            "Veja \"Assinatura do APK\" no README.",
    )
}

android {
    namespace = "com.miagames.miagames"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.miagames.miagames"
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
        if (releaseStoreFile != null) {
            create("release") {
                keyAlias = keystoreProperty("keyAlias")
                keyPassword = keystoreProperty("keyPassword")
                storePassword = keystoreProperty("storePassword")
                storeFile = releaseStoreFile
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (releaseStoreFile != null) {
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
