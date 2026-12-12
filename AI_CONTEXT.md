# Contexto Técnico del Proyecto (`AI_CONTEXT.md`)

Este documento resume las decisiones arquitectónicas, restricciones de plataforma y principios de diseño que definen a **AmberCode IDE**.

---

## 1. Propósito del Sistema

AmberCode es un **entorno de desarrollo móvil de código abierto impulsado por AI**, con **entorno Linux real embebido (Alpine + PRoot)**, enfocado en que tanto el usuario como la AI puedan programar aplicaciones web, scripts (`Python`, `Node.js`, `Shell`, `Rust`) y servidores locales directamente desde un teléfono Android.

---

## 2. Arquitectura Híbrida: Flutter (UI) + Rust (Núcleo)

La lógica crítica del IDE reside en Rust y se expone mediante `flutter_rust_bridge` (`2.13.0`):

1. **Almacenamiento y Workspaces (`workspace.rs`)**:
   - Opera sobre `ambercode_workspaces`, sanitizando todas las rutas (`sanitize_relative_path`) para bloquear *path traversal* (`..`) y omitiendo carpetas pesadas (`node_modules`, `.git`, `dist`, `target`, `__pycache__`) al listar contexto.
2. **Edición por Líneas y Snapshots (`snapshots.rs`)**:
   - Lectura con numeración y rangos (`read_file_with_lines`), edición exacta por rango de líneas (`edit_file_exact_lines`) y **Cápsula del Tiempo** en `.ambercode_snapshots/` con restauración atómica.
3. **Entorno Linux Real (`linux_env.rs`)**:
   - Descomprime `alpine-minirootfs` en `filesDir/linux_rootfs` con `flate2` + `tar` puros en Rust, configura `/etc/resolv.conf` y `/etc/apk/repositories`.
   - Ejecuta comandos y sesiones interactivas bidireccionales (`Stdio::piped()`, streaming en vivo, `y/n`, `stdin`, `CTRL+C`/`CTRL+D`) compartidas entre usuario y AI vía `libproot.so` montando el proyecto en `/workspace`, además de servidores dev en segundo plano.
4. **Editor Profesional y Diagnósticos (`re_editor` + `analyzer.rs`)**:
   - La interfaz de edición usa `re_editor` + `re_highlight` (MIT) con tema *Apothecary Forge* (`apothecary_code_theme.dart`), *code folding*, deshacer/rehacer y buscar/reemplazar, apoyado por diagnósticos estructurales síncronos en Rust (`#[frb(sync)]`).
5. **Servidor de Vista Previa (`preview_server.rs`)**:
   - Levanta un servidor HTTP asíncrono con `tokio` en `127.0.0.1:<puerto_efímero>` con `Cache-Control: no-store` e inyección de `window.AmberConsole`.
6. **Agente AI en Streaming (`ai_agent.rs`)**:
   - Realiza peticiones HTTPS con `reqwest` + `rustls` (`ring` + raíces `webpki-root-certs` vía `tls_certs_only` para evitar panics de `rustls-platform-verifier` en Android) transmitiendo SSE en tiempo real (`:streamGenerateContent?alt=sse` y `stream: true`) con un bucle multi-paso pausable de hasta 10 rondas y 10 herramientas reales para Gemini REST, **NVIDIA NIM** (`minimaxai/minimax-m3.1-flash`) y endpoints OpenAI-compatible; permite ajustar el nivel de razonamiento (`Off`, `Low`, `Medium`, `High`, `Max`) desde AI Studio y transmite el pensamiento (`ReasoningDelta` / `reasoning_text`) hacia una **pastilla colapsable** en cada respuesta.
7. **Escudo Antimalware (`security_shield.rs`)**:
   - Integra Firewall de comandos, `--ignore-scripts` en cuarentena (`.ambercode_quarantine/`), consulta por lotes a **OSV.dev (`OpenSSF Malicious Packages`)** y escáner local **`yara-x`** (`64-bit`) / `aho-corasick` + `regex` (`32-bit`) sobre código fuente y paquetes `.whl`/`.tar.gz`.

---

## 3. Entorno Linux sin Root y Restricciones W^X de Android 10+

- **Empaquetado ejecutable**: Android 10+ (`targetSdk >= 29`) impide ejecutar binarios extraídos en carpetas escribibles (`filesDir`). Por ello, `mobile_app/scripts/setup_linux_env.sh` descarga `proot`, `libtalloc` y `libandroid-shmem` (`libandroid-shmem.so`) de Termux para `arm64-v8a` y `armeabi-v7a`, parchea la cadena ELF `libtalloc.so.2\0` -> `libtalloc.so\0\0\0` (misma longitud de 15 bytes para no alterar alineación de 16 KB) y los empaqueta en `jniLibs/` con `android:packaging.jniLibs.useLegacyPackaging = true`.
- **Puente Android (`MainActivity.kt`)**: Expone `MethodChannel("com.ambercode.ide/runtime")` (`getRuntimeInfo`) para informar a Rust las rutas exactas `nativeLibraryDir`, `filesDir` y arquitectura (`is64Bit`).

---

## 4. Modelo BYOK (API Key del Usuario)

- La app **no incluye claves compartidas ni backend propio** para AI.
- La API Key del usuario se cifra en el teléfono con `flutter_secure_storage` v11 (Android Keystore).

---

## 5. Sistema Visual (*Apothecary Forge*)

Restricción explícita de diseño: **no utilizar colores azules, morados ni tonos apagados**.

- **Lienzo principal**: `#121614` (Carbón bosque profundo)
- **Paneles estructurales**: `#181E1A`
- **Superficies elevadas**: `#222A25`
- **Texto principal**: `#F4F1EA` (Crema hueso)
- **Acento primario / Keywords**: `#F5A623` (Ámbar vibrante)
- **Éxito / Strings / Ejecución**: `#2ECC71` (Esmeralda)
- **Acciones / Funciones / Errores**: `#FF6B5B` (Coral)
- **Constantes / Números**: `#E5C158` (Miel dorada)

La navegación está separada en dos niveles: Hub principal (**Proyectos** y **Ajustes**) y espacio de trabajo al entrar a un proyecto (**Editor**, **AI Studio**, **Linux** y **Preview**, con botón atrás para volver a Proyectos), apoyada por modales puntuales (`FileExplorerSheet`, `NewProjectModal`, `SnapshotSheet`, `SecurityApprovalSheet`, visor de herramientas y servidores).

---

## 6. Compilación Android y Flujo sin PC

- **Arquitecturas móviles soportadas (32 y 64 bits ARM)**: `armeabi-v7a` y `arm64-v8a` (se omiten `x86` y `x86_64`).
- **Integración Gradle**: `android/app/build.gradle.kts` vincula `buildRustNdk` a `preBuild` generando `librust_lib_ambercode.so` para ambos ABIs ARM y Flutter produce 2 APKs divididos (`--split-per-abi`).
- **Red local segura**: `network_security_config.xml` permite tráfico HTTP local únicamente hacia `127.0.0.1` y `localhost`.

---

## 7. Licencias y Código Abierto

- **AmberCode IDE es software de código abierto**, lo que habilita distribuir el entorno **PRoot** (`GPLv2+`) y **Alpine Linux / BusyBox** (`GPLv2`) junto a dependencias Rust/Dart permisivas (`MIT`, `Apache-2.0`, `BSD-3-Clause` como `yara-x`).
- Se evita incluir marcas registradas protegidas en nombres de archivos, identificadores o branding de la aplicación.
