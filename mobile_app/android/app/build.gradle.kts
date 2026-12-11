// Configuración de la app Android para AmberCode IDE.
// Incluye compilación nativa de Rust mediante `cargo-ndk` integrada directamente en `preBuild`
// para las arquitecturas de 32 bits (armeabi-v7a, x86) y 64 bits (arm64-v8a, x86_64),
// lista para generar APKs universales o divididos para Uptodown / instalación directa.

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.ambercode.ide"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.ambercode.ide"
        // Android 7.0 (API 24) requerido por Flutter 3.50.3 sin warnings, flutter_secure_storage v11 y WebView moderno.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Soporte explícito para arquitecturas de 32 y 64 bits.
        ndk {
            abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a", "x86", "x86_64"))
        }
    }

    buildTypes {
        release {
            // Firma de prueba/depuración para compilación automatizada; puede reemplazarse con keystore propio.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

// Tarea Gradle que compila obligatoriamente la librería Rust para 32-bit y 64-bit antes de empaquetar el APK.
tasks.register<Exec>("buildRustNdk") {
    group = "rust"
    description = "Compila rust_lib_ambercode (.so) para armeabi-v7a, arm64-v8a, x86 y x86_64 usando cargo-ndk."
    workingDir = file("../../rust")
    commandLine(
        "cargo", "ndk",
        "-t", "armeabi-v7a",
        "-t", "arm64-v8a",
        "-t", "x86",
        "-t", "x86_64",
        "-o", "../android/app/src/main/jniLibs",
        "build", "--release"
    )
}

tasks.configureEach {
    if (name == "preBuild") {
        dependsOn("buildRustNdk")
    }
}

flutter {
    source = "../.."
}
