# AmberCode IDE (Móvil: Flutter + Dart + Rust)

Entorno de desarrollo web para Android con asistente AI integrado usando tu propia API Key.

## Stack y Versiones
- **Flutter**: `3.50.2`
- **Dart**: `3.14.2`
- **Rust**: `1.100.1`
- **Puente nativo**: `flutter_rust_bridge 2.13.0` + `cargo-ndk`
- **Arquitecturas Android ARM**: `arm64-v8a` (64 bits) y `armeabi-v7a` (32 bits), omitiendo `x86`/`x86_64`

## Estructura Modular
- `rust/src/workspace.rs`: Gestión de proyectos web y CRUD de archivos locales.
- `rust/src/analyzer.rs`: Tokenizador de sintaxis (HTML, CSS, JS, JSON) y diagnósticos estructurales.
- `rust/src/preview_server.rs`: Servidor HTTP local en Tokio (`127.0.0.1`) con puente de consola JS.
- `rust/src/ai_agent.rs`: Cliente HTTP (`reqwest` + `rustls`) para Gemini REST u OpenAI-compatible con historial de chat previo usando la API Key personal del usuario.
- `lib/screens/`: Hub principal (`Proyectos`, `Ajustes`) y espacio de proyecto (`Editor`, `AI Studio`, `Preview` con botón atrás).

## Compilación sin PC (GitHub Actions - APKs Debug divididos)
Al subir cambios a `main` (o ejecutar manualmente `workflow_dispatch`), `.github/workflows/build_android_apk.yml` usa caché para **Flutter/Pub**, **Rust/Cargo** (`Swatinem/rust-cache`) y **Gradle**, y ejecuta los scripts de `scripts/` (`build_debug_apk.sh`, `rust_unit_tests.sh`, `prepare_android_gradle.sh`) para descargar dependencias, correr pruebas de Rust/Flutter, generar bindings FFI y compilar 2 APKs separados (`app-arm64-v8a-debug.apk` y `app-armeabi-v7a-debug.apk`).
