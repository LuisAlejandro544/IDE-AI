# Guía para Agentes de Desarrollo (`AGENTS.md`)

Instrucciones operativas obligatorias para cualquier agente o desarrollador asistido por AI que modifique este repositorio.

---

## 1. Principios de Arquitectura

1. **Respetar la separación modular**:
   - Toda la lógica pesada (archivos, parseo de sintaxis, servidor HTTP, entorno Linux PRoot/Alpine, Escudo OSV.dev/YARA-X, snapshots y llamadas a API AI con herramientas) debe residir en `mobile_app/rust/src/`.
   - La capa `mobile_app/lib/` debe mantenerse enfocada en UI, estado ligero (`IdeController`) e interacción táctil.
   - No reemplazar funciones implementadas en Rust por fallbacks en Dart o Kotlin (Kotlin en `MainActivity.kt` solo expone rutas nativas de Android como `nativeLibraryDir` vía `MethodChannel`).
2. **Mantener pantallas independientes**:
   - No amontonar editor, explorador, chat AI, terminal Linux, consola y vista previa en una sola vista.
   - Separar la navegación en dos niveles: Hub principal (`ProjectsScreen`, `SettingsScreen`) y espacio de proyecto (`EditorScreen`, `AiStudioScreen`, `TerminalScreen`, `PreviewScreen` con botón atrás), recurriendo a popups/bottom sheets solo para subflujos puntuales (ej. `FileExplorerSheet`, `NewProjectModal`, `SnapshotSheet`, `SecurityApprovalSheet`).
3. **No alterar el diseño sin solicitud expresa**:
   - Conservar la paleta cálida (*Apothecary Forge*: carbón `#121614`, ámbar `#F5A623`, esmeralda `#2ECC71`, coral `#FF6B5B`).
   - Prohibido introducir azules, morados o tonos lavados/apagados.

---

## 2. Reglas para Rust y Puente FFI (`flutter_rust_bridge`)

- Definir todos los tipos compartidos (structs y enums públicos) dentro de `mobile_app/rust/src/api/models.rs` y las funciones públicas en `mobile_app/rust/src/api/ide_api.rs`.
- Evitar `u64`/`i64` en structs que Flutter construya con literales enteros simples; preferir `u32` para mantener compatibilidad directa con `int` de Dart.
- No añadir crates que requieran compilación C compleja con OpenSSL o CMake para Android; mantener `reqwest` con `rustls` (`ring`), descompresión pura en Rust (`flate2` + `tar` + `zip`) y reglas de arquitectura condicional (`yara-x` en `target_pointer_width = "64"` y motor puro `aho-corasick` + `regex` en `target_pointer_width = "32"` para `armeabi-v7a`).
- Al ejecutar pruebas unitarias de Rust, usar `cargo check` y `cargo clean` en directorio temporal aislado (como en `mobile_app/scripts/rust_unit_tests.sh`) para no corromper la caché NDK de `rust/target`.

---

## 3. Reglas para Android, Scripts y CI/CD

- Cualquier cambio en Android debe preservar soporte separado para móviles ARM de **32 bits** (`armeabi-v7a`) y **64 bits** (`arm64-v8a`), omitiendo arquitecturas de PC (`x86`, `x86_64`) y generando 2 APKs divididos por ABI.
- `android/app/build.gradle.kts` debe mantener la tarea `buildRustNdk` vinculada a `preBuild` y `useLegacyPackaging = true` para extraer `libproot.so`, `libtalloc.so` y `libproot_loader.so` ejecutables en `nativeLibraryDir` (W^X Android 10+).
- El usuario compila desde GitHub Actions sin PC: cualquier nuevo paso de build debe quedar automatizado dentro de `mobile_app/scripts/*.sh` (incluyendo `setup_linux_env.sh`) y `.github/workflows/build_android_apk.yml`, conservando las cachés de Flutter, Rust, Linux assets y Gradle.

---

## 4. Calidad, Licencias y Seguridad

- **Documentación en código**: Cada archivo nuevo o modificado debe incluir un encabezado claro explicando qué hace su lógica.
- **Proyecto de Código Abierto y Licencias**: AmberCode IDE es un proyecto de código abierto. Se permite integrar componentes open source del entorno Linux embebido (**PRoot** GPLv2+ y **Alpine/BusyBox** GPLv2) junto con crates Rust y paquetes Dart compatibles. Evitar licencias propietarias o incompatibles.
- **Sin claves hardcodeadas**: Nunca incluir API Keys en el repositorio ni en variables de compilación de la app móvil. Toda clave AI la provee el usuario en tiempo de ejecución.
- **Marcas registradas**: Evitar usar nombres comerciales protegidos en nombres de archivos, paquetes o títulos de la app.
- **Entorno web raíz (`src/`)**: Mantener `src/App.tsx` como "Hello World" limpio para que el entorno web compile y ejecute sin interferir con `mobile_app/`.
