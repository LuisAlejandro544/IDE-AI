# Contexto Técnico del Proyecto (`AI_CONTEXT.md`)

Este documento resume las decisiones arquitectónicas, restricciones de plataforma y principios de diseño que definen a **AmberCode IDE**.

---

## 1. Propósito del Sistema

AmberCode es un **entorno de desarrollo móvil impulsado por AI** (similar en concepto a los IDEs con AI de PC), enfocado inicialmente en que tanto el usuario como la AI puedan programar **aplicaciones web** (`HTML`, `CSS`, `JavaScript`, `JSON`, `SVG`) directamente desde un teléfono Android.

---

## 2. Arquitectura Híbrida: Flutter (UI) + Rust (Núcleo)

La lógica crítica del IDE **no** vive en Dart ni en Kotlin de respaldo; se implementa de forma real en Rust y se expone mediante `flutter_rust_bridge` (`2.13.0`):

1. **Almacenamiento y Workspaces (`workspace.rs`)**:
   - Opera sobre el directorio privado de documentos de la app (`ambercode_workspaces`).
   - Sanitiza todas las rutas relativas (`sanitize_relative_path`) para bloquear *path traversal* (`..`).
2. **Análisis y Coloreado (`analyzer.rs`)**:
   - Tokeniza código fuente devolviendo rangos UTF-16 exactos para `TextSpan` de Flutter mediante llamadas FFI síncronas (`#[frb(sync)]`), evitando congelar la UI.
3. **Servidor de Vista Previa (`preview_server.rs`)**:
   - Levanta un servidor HTTP asíncrono con `tokio` en `127.0.0.1:<puerto_efímero>`.
   - Sirve archivos estáticos con `Cache-Control: no-store` e inyecta en HTML un puente ligero (`window.AmberConsole`) para reenviar `console.log`, `warn`, `error` y `window.onerror` hacia `webview_flutter`.
4. **Agente AI (`ai_agent.rs`)**:
   - Realiza peticiones HTTPS directas usando `reqwest` + `rustls` (con proveedor `ring` para compilar limpiamente con NDK sin depender de OpenSSL en C).

---

## 3. Modelo BYOK (API Key del Usuario)

- La app **no incluye claves compartidas ni backend propio** para AI.
- El usuario introduce su propia API Key en la pantalla **Ajustes**, la cual se almacena cifrada en el dispositivo mediante `flutter_secure_storage` v11 (`AndroidOptions()` con RSA OAEP + AES-GCM en Android Keystore, `minSdk >= 23`).
- Todo costo de tokens recae directamente en la cuenta del proveedor elegido por el usuario.

---

## 4. Sistema Visual (*Apothecary Forge*)

Restricción explícita de diseño: **no utilizar colores azules, morados ni tonos apagados**.

- **Lienzo principal**: `#121614` (Carbón bosque profundo)
- **Paneles estructurales**: `#181E1A`
- **Superficies elevadas**: `#222A25`
- **Texto principal**: `#F4F1EA` (Crema hueso)
- **Acento primario / Keywords**: `#F5A623` (Ámbar vibrante)
- **Éxito / Strings / Ejecución**: `#2ECC71` (Esmeralda)
- **Acciones / Funciones / Errores**: `#FF6B5B` (Coral)
- **Constantes / Números**: `#E5C158` (Miel dorada)

La navegación está separada en dos niveles: pantalla principal (**Proyectos** y **Ajustes**) y espacio de trabajo al entrar a un proyecto (**Editor**, **AI Studio** y **Preview**, con botón atrás para volver a Proyectos), apoyada por modales puntuales (Explorador de archivos, Diagnósticos, Nuevo Proyecto, Vista previa de archivo AI).

---

## 5. Compilación Android y Flujo sin PC

- **Arquitecturas móviles soportadas (32 y 64 bits ARM)**: `armeabi-v7a` y `arm64-v8a` (se omiten `x86` y `x86_64`).
- **Integración Gradle**: `android/app/build.gradle.kts` registra la tarea `buildRustNdk` en `preBuild` ejecutando `cargo ndk` para compilar `librust_lib_ambercode.so` para `armeabi-v7a` y `arm64-v8a`, y Flutter genera 2 APKs divididos por ABI (`--split-per-abi`).
- **Red local segura**: `network_security_config.xml` permite tráfico HTTP sin TLS únicamente hacia `127.0.0.1` y `localhost` para la vista previa local, manteniendo HTTPS obligatorio para cualquier API externa.
- **Distribución**: Orientado a instalación directa de APK o tiendas de terceros (como Uptodown), compilado automáticamente en GitHub Actions mediante `mobile_app/scripts/*.sh` en dos artefactos separados (64 bits y 32 bits).

---

## 6. Licencias y Cumplimiento Legal

- Todas las dependencias en `Cargo.toml` y `pubspec.yaml` utilizan licencias permisivas (`MIT`, `Apache-2.0`, `BSD-3-Clause`).
- Se evita incluir marcas registradas protegidas en nombres de archivos, identificadores o branding de la aplicación.
