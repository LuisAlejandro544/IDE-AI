# Estructura del Repositorio

Este archivo describe la organización modular de todo el repositorio. La aplicación móvil principal vive dentro de `mobile_app/`, mientras que la raíz contiene el flujo de CI/CD, la documentación arquitectónica y un punto de entrada web mínimo ("Hello World") requerido por el entorno de previsualización web.

```text
.
├── .github/
│   └── workflows/
│       └── build_android_apk.yml          # Workflow CI/CD con caché para compilar 2 APKs Debug ARM (64 y 32 bits)
│
├── mobile_app/                            # Aplicación móvil nativa (Flutter + Dart + Rust)
│   ├── README.md                          # Resumen técnico específico de la app móvil
│   ├── pubspec.yaml                       # Dependencias Flutter/Dart y assets Alpine Linux
│   ├── analysis_options.yaml              # Reglas de análisis estático Dart
│   ├── flutter_rust_bridge.yaml           # Configuración de generación FFI Rust <-> Dart
│   │
│   ├── assets/
│   │   └── linux/                         # Destino en CI para alpine-minirootfs-arm64/arm32.tar.gz
│   │
│   ├── scripts/                           # Scripts .sh modulares para CI/CD y compilación
│   │   ├── setup_android_sdk.sh           # Acepta licencias SDK, valida platform-tools y NDK 27+
│   │   ├── setup_linux_env.sh             # Descarga y parchea PRoot + talloc + Alpine (ARM32/ARM64)
│   │   ├── rust_unit_tests.sh             # Ejecuta cargo fetch, cargo check, cargo test y cargo clean
│   │   ├── prepare_android_gradle.sh      # Genera android/local.properties y gradlew si falta
│   │   └── build_debug_apk.sh             # Orquesta dependencias, FFI, tests, Linux y flutter build apk
│   │
│   ├── rust/                              # Motor nativo de AmberCode en Rust
│   │   ├── Cargo.toml                     # Crates Rust (flutter_rust_bridge, tokio, reqwest, yara-x, zip, tar)
│   │   └── src/
│   │       ├── lib.rs                     # Raíz de la librería `rust_lib_ambercode`
│   │       ├── frb_generated.rs           # Archivo puente regenerado por flutter_rust_bridge_codegen
│   │       ├── workspace.rs               # Gestión de proyectos, plantillas y CRUD seguro de archivos
│   │       ├── snapshots.rs               # Lectura/edición exacta por líneas y Cápsula del Tiempo
│   │       ├── linux_env.rs               # Extracción Alpine, terminal interactiva PRoot y servidores dev
│   │       ├── security_shield.rs         # Escudo antimalware: OSV.dev + yara-x + Cuarentena + Firewall
│   │       ├── analyzer.rs                # Tokenizador de sintaxis y diagnósticos estructurales
│   │       ├── preview_server.rs          # Servidor HTTP local en Tokio + inyección de consola JS
│   │       ├── ai_agent.rs                # Agente AI SSE (Gemini, NVIDIA NIM/M3.1 Flash, OpenAI) con 10 herramientas y flujo de razonamiento
│   │       └── api/
│   │           ├── mod.rs                 # Exporta la API pública hacia Flutter
│   │           ├── models.rs              # DTOs, streams y enums compartidos entre Rust y Dart
│   │           └── ide_api.rs             # Funciones y streams FFI expuestos por flutter_rust_bridge
│   │
│   ├── lib/                               # Interfaz móvil modular en Flutter + Dart
│   │   ├── main.dart                      # Inicializa RustLib (`librust_lib_ambercode.so`) y arranca la app
│   │   ├── theme/
│   │   │   ├── apothecary_theme.dart      # Paleta cálida Apothecary Forge (sin azules ni morados)
│   │   │   └── apothecary_code_theme.dart # Tema Apothecary Forge y lenguajes para re_editor/re_highlight
│   │   ├── models/
│   │   │   └── ide_models.dart            # Modelos UI (pestañas, terminal en vivo, ajustes AI, consola, chat)
│   │   ├── services/
│   │   │   ├── settings_service.dart      # Bóveda cifrada con flutter_secure_storage para API Keys
│   │   │   └── ide_controller.dart        # Controlador global, MethodChannel Android, streams FFI y ZIP
│   │   ├── widgets/
│   │   │   ├── quick_symbol_bar.dart      # Barra táctil de símbolos de programación sobre el teclado
│   │   │   ├── file_explorer_sheet.dart   # Modal explorador de archivos y carpetas del proyecto
│   │   │   ├── new_project_modal.dart     # Diálogo selector de plantillas web
│   │   │   ├── snapshot_sheet.dart        # Modal Cápsula del Tiempo para guardar/restaurar snapshots
│   │   │   └── security_approval_sheet.dart # Modal de confirmación/reporte OSV.dev + YARA-X + Firewall
│   │   └── screens/
│   │       ├── home_shell.dart            # Hub (Proyectos/Ajustes) y Proyecto (Editor/AI/Linux/Preview)
│   │       ├── projects_screen.dart       # Pantalla 1: Hub de proyectos y exportación ZIP
│   │       ├── editor_screen.dart         # Pantalla 2: Editor `re_editor` con folding, undo/redo y buscar
│   │       ├── ai_studio_screen.dart      # Pantalla 3: Agente AI SSE, herramientas en vivo, selector y pastilla colapsable de razonamiento y y/n
│   │       ├── terminal_screen.dart       # Pantalla 4: Terminal Alpine interactiva (usuario + AI) y servidores
│   │       ├── preview_screen.dart        # Pantalla 5: WebView en vivo (Rust o servidor Linux) + consola
│   │       └── settings_screen.dart       # Pantalla 6: Bóveda de API Key (Gemini, NVIDIA NIM, OpenAI) y editor
│   │
│   ├── android/                           # Configuración Android Gradle + NDK (32 y 64 bits)
│   │   ├── build.gradle.kts               # Configuración raíz de Gradle
│   │   ├── settings.gradle.kts            # Carga del plugin Flutter Gradle
│   │   ├── gradle.properties              # Parámetros JVM y AndroidX
│   │   ├── gradle/wrapper/                # Configuración del Gradle Wrapper 8.10.2
│   │   └── app/
│   │       ├── build.gradle.kts           # ABIs ARM 32/64, useLegacyPackaging y tarea `buildRustNdk`
│   │       └── src/main/
│   │           ├── AndroidManifest.xml    # Permiso INTERNET y configuración de red local
│   │           ├── kotlin/com/ambercode/ide/MainActivity.kt # Canal nativo de rutas PRoot/W^X
│   │           └── res/                   # Tema de arranque, icono adaptativo y network_security_config
│   │
│   └── test/
│       └── ide_models_test.dart           # Pruebas unitarias en Dart
│
├── src/                                   # Entorno web mínimo ("Hello World") del contenedor
│   ├── App.tsx
│   ├── main.tsx
│   ├── index.css
│   ├── hello.ts
│   └── hello.test.ts
│
├── README.md                              # Visión general del IDE móvil con AI y Linux
├── ROADMAP.md                             # Hoja de ruta de funcionalidades
├── STRUCTURE.md                           # Este documento de estructura
├── AI_CONTEXT.md                          # Contexto técnico para humanos y AI
├── AGENTS.md                              # Guía de reglas para agentes de código
└── README_AI.md                           # Documentación técnica del agente AI y herramientas
```
