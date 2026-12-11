# AmberCode IDE (Móvil: Flutter + Dart + Rust + Linux)

Entorno de desarrollo móvil **de código abierto** para Android con entorno **Linux real embebido (PRoot + Alpine)** y agente AI autónomo con herramientas usando tu propia API Key.

## Stack y Versiones
- **Flutter**: `3.50.2`
- **Dart**: `3.14.2`
- **Rust**: `1.100.1`
- **Puente nativo**: `flutter_rust_bridge 2.13.0` + `cargo-ndk`
- **Entorno Linux embebido**: `PRoot` + `Alpine minirootfs` (compilación y empaquetado separado para `arm64-v8a` 64 bits y `armeabi-v7a` 32 bits, omitiendo `x86`/`x86_64`)

## Estructura Modular
- `rust/src/workspace.rs`: Gestión de proyectos y CRUD seguro de archivos locales.
- `rust/src/snapshots.rs`: Lectura/edición exacta por líneas y **Cápsula del Tiempo** (snapshots automáticos).
- `rust/src/linux_env.rs`: Extracción de Alpine minirootfs, terminal interactiva bidireccional PRoot (`/workspace`, `y/n`, `stdin`, `Ctrl+C`) y servidores en segundo plano.
- `rust/src/security_shield.rs`: Escudo antimalware multicapa (OSV.dev OpenSSF Malicious Packages + `yara-x` / Rust puro + cuarentena `--ignore-scripts` + Firewall).
- `rust/src/analyzer.rs`: Diagnósticos estructurales y tokenización de código fuente.
- `rust/src/preview_server.rs`: Servidor HTTP local en Tokio (`127.0.0.1`) con puente de consola JS.
- `rust/src/ai_agent.rs`: Agente AI en streaming SSE en tiempo real (Gemini REST, NVIDIA NIM con `minimaxai/minimax-m3.1-flash` y OpenAI-compatible) con **10 herramientas reales**, esfuerzo de razonamiento configurable, streaming de pensamiento (`ReasoningDelta`) y flujo pausable de confirmación de seguridad.
- `lib/screens/`: Hub principal (`Proyectos`, `Ajustes` con soporte Gemini/OpenAI/NVIDIA NIM) y espacio de proyecto (`Editor` con `re_editor`, `AI Studio` en streaming + control y pastilla colapsable de razonamiento, `Terminal Linux` interactiva, `Preview` con botón atrás).

## Compilación sin PC (GitHub Actions - APKs Debug divididos)
Al subir cambios a `main` (o ejecutar manualmente `workflow_dispatch`), `.github/workflows/build_android_apk.yml` usa caché para **Flutter/Pub**, **Rust/Cargo** (`Swatinem/rust-cache`), **binarios PRoot/Alpine** y **Gradle**, y ejecuta los scripts de `scripts/` (`build_debug_apk.sh`, `setup_linux_env.sh`, `rust_unit_tests.sh`, `prepare_android_gradle.sh`) para descargar dependencias, correr pruebas de Rust/Flutter, generar bindings FFI y compilar 2 APKs separados (`app-arm64-v8a-debug.apk` y `app-armeabi-v7a-debug.apk`).
