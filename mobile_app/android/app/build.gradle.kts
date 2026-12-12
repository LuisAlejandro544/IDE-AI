// Configuración de la app Android para AmberCode IDE.
// Incluye compilación nativa de Rust mediante `cargo-ndk` integrada directamente en `preBuild`
// únicamente para arquitecturas móviles ARM de 32 bits (armeabi-v7a) y 64 bits (arm64-v8a),
// omitiendo arquitecturas de PC (x86 / x86_64) para generar APKs divididos por ABI.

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
    }

    buildTypes {
        release {
            // Firma de prueba/depuración para compilación automatizada; puede reemplazarse con keystore propio.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    packaging {
        jniLibs {
            // Necesario para que Android extraiga libproot.so, libproot_loader.so, libtalloc.so
            // y libandroid-shmem.so en nativeLibraryDir con permiso de ejecución en Android 10+ (W^X).
            useLegacyPackaging = true
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

// Tarea Gradle que compila la librería Rust solo para móviles ARM (32-bit y 64-bit) antes de empaquetar los APKs.
tasks.register<Exec>("buildRustNdk") {
    group = "rust"
    description = "Compila rust_lib_ambercode (.so) para armeabi-v7a y arm64-v8a usando cargo-ndk."
    workingDir = file("../../rust")
    doFirst {
        delete(file("../android/app/src/main/jniLibs/x86"))
        delete(file("../android/app/src/main/jniLibs/x86_64"))
    }
    commandLine(
        "cargo", "ndk",
        "-t", "armeabi-v7a",
        "-t", "arm64-v8a",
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
