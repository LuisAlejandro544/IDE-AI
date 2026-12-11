# AmberCode IDE

**AmberCode** es un entorno de desarrollo móvil **de código abierto** impulsado por inteligencia artificial (AI) y un entorno **Linux real embebido (Alpine + PRoot)**, diseñado para ofrecer en Android una experiencia equivalente a los IDEs modernos con AI de escritorio/PC.

Está pensado para desarrolladores que programan directamente desde su teléfono sin depender de una computadora, combinando una interfaz táctil modular en **Flutter + Dart** con un motor nativo en **Rust**.

---

## Visión del Proyecto

- **IDE completo con AI autónoma y Linux en el móvil**: No es un simple editor de texto. Tanto tú como el agente AI pueden explorar proyectos, crear o editar líneas exactas de código, instalar paquetes (`apk`, `npm`, `pip`), ejecutar scripts reales en Alpine Linux (`/workspace`), levantar servidores en segundo plano y depurar en vivo desde Preview.
- **Escudo Antimalware Multicapa**: Protege tu teléfono cuando la AI descarga paquetes o ejecuta comandos combinando verificación en **OSV.dev (`OpenSSF Malicious Packages`)**, escáner local **`yara-x`** en Rust puro y **cuarentena + `--ignore-scripts` + Firewall de comandos**.
- **Cápsula del Tiempo (Snapshots)**: Antes de que la AI modifique archivos con sus herramientas, Rust guarda un snapshot automático para revertir cambios con un solo toque.
- **Modelo BYOK (Trae tu propia API Key)**: Cada usuario configura su propia clave de API cifrada localmente en su teléfono, asumiendo directamente su propio consumo sin intermediarios ni suscripciones obligatorias.

---

## Stack Tecnológico

| Capa | Tecnología | Rol |
| :--- | :--- | :--- |
| **Interfaz Móvil** | **Flutter** (`stable`) + **Dart** | 6 pantallas independientes (`Proyectos`, `Ajustes`, `Editor`, `AI Studio`, `Terminal Linux`, `Preview`), editor profesional `re_editor`, barra táctil de símbolos y modales (`Explorador`, `Cápsula del Tiempo`). |
| **Motor Nativo** | **Rust** (`stable`) | Workspaces, diagnósticos, edición por línea, snapshots (`snapshots.rs`), agente AI SSE (`ai_agent.rs`), Escudo de Seguridad (`security_shield.rs`), servidor HTTP (`preview_server.rs`) y terminal interactiva (`linux_env.rs`). |
| **Escudo Antivirus** | **OSV.dev** + **yara-x** + Cuarentena | Pre-verificación `OpenSSF Malicious Packages` (`MAL-*`), reglas locales YARA-X / Rust puro (64 y 32 bits), `--ignore-scripts`, inspección de `.whl`/`.tar.gz` y Firewall de comandos. |
| **Entorno Linux Embebido** | **PRoot** + **Alpine Linux** (`aarch64` / `armv7`) | Shell Linux real sin root e interactiva (`stdin`/`y/n`/`Ctrl+C`) para ARM 32 y 64 bits, cumpliendo W^X de Android 10+ desde `nativeLibraryDir`. |
| **Puente FFI** | `flutter_rust_bridge` `2.13.0` + `cargo-ndk` | Comunicación tipada asíncrona, síncrona y en *streams* en tiempo real entre Dart y Rust para Android ARM de **32 y 64 bits**. |
| **Seguridad Local** | `flutter_secure_storage` `11.x` | Almacenamiento cifrado en dispositivo (Android Keystore) para la API Key del usuario. |
| **CI/CD en la Nube** | GitHub Actions + scripts `.sh` | Compilación automática de 2 **APKs Debug** separados (`arm64-v8a` y `armeabi-v7a`) con caché de Flutter, Rust, Linux assets y Gradle sin necesidad de PC. |

---

## Pantallas Principales

- **Hub Principal (`Proyectos` y `Ajustes`)**:
  1. **Proyectos**: Centro de proyectos con búsqueda, plantillas iniciales (*App Interactiva*, *Landing Moderna*, *Juego Canvas 2D*, *Web en Blanco*) y exportación a `.zip`.
  2. **Ajustes y API Key**: Bóveda local para elegir proveedor (`Gemini API`, `OpenAI / Compatible` o **`NVIDIA NIM`** para pruebas con `minimaxai/minimax-m3.1-flash`), clave personal, modelo y preferencias del editor.
- **Dentro de un Proyecto (`Editor`, `AI Studio`, `Linux` y `Preview`, con botón atrás)**:
  3. **Editor**: Basado en `re_editor` + `re_highlight` (licencia MIT) con tema *Apothecary Forge*, numeración de líneas, plegado de código (*code folding*), deshacer/rehacer, buscar y reemplazar (Regex/`Aa`), diagnósticos en Rust y **Cápsula del Tiempo**.
  4. **AI Studio**: Agente autónomo en **streaming SSE en tiempo real** con **10 herramientas reales** visibles en vivo conforme se ejecutan, selector en el mismo chat del **nivel de razonamiento** (`Desactivado`, `Bajo`, `Medio`, `Alto`, `Máximo`), **pastilla colapsable de razonamiento** (`Pensando` / `Razonamiento`) para inspeccionar el pensamiento del modelo bajo demanda, controles compartidos `y/n` para terminal interactiva, confirmación de seguridad y reversión instantánea por snapshot.
  5. **Terminal Linux**: Shell real Alpine + PRoot interactiva en tiempo real (`y/n`, `stdin`, `Ctrl+C`, `Ctrl+D`) compartida entre usuario y AI, instalador rápido de paquetes, auditoría manual **YARA-X + OSV.dev** y gestor de servidores en segundo plano.
  6. **Vista Previa**: Navegador integrado conectado al servidor HTTP estático de Rust (`127.0.0.1`) o a cualquier servidor Linux activo (Node, Python, Vite), con consola JS en vivo y botón **"Enviar a AI"**.

---

## Compilación Automática (Sin PC)

El repositorio incluye el flujo `.github/workflows/build_android_apk.yml` apoyado en `mobile_app/scripts/`:

- Descarga dependencias de Flutter/Dart, crates de Rust, binarios `proot` + `libtalloc` y `alpine-minirootfs` para ARM 32/64 bits usando caché persistente.
- Genera automáticamente los bindings de `flutter_rust_bridge`.
- Ejecuta `cargo check`, `cargo test`, `flutter analyze` y `flutter test`.
- Compila la librería nativa Rust únicamente para móviles ARM (`arm64-v8a` y `armeabi-v7a`, omitiendo `x86`/`x86_64`).
- Genera y publica 2 artefactos separados listos para descargar e instalar en Android: `ambercode-debug-apk-64bit-arm64-v8a` (`app-arm64-v8a-debug.apk`) y `ambercode-debug-apk-32bit-armeabi-v7a` (`app-armeabi-v7a-debug.apk`).

---

## Documentación Relacionada

- [ROADMAP.md](./ROADMAP.md) — Evolución por fases del IDE móvil con Linux y agente AI autónomo.
- [STRUCTURE.md](./STRUCTURE.md) — Árbol completo de archivos y módulos del repositorio.
- [AI_CONTEXT.md](./AI_CONTEXT.md) — Contexto técnico, entorno Linux PRoot/Alpine y restricciones de diseño.
- [AGENTS.md](./AGENTS.md) — Reglas y convenciones para agentes de programación que trabajen en este código.
- [README_AI.md](./README_AI.md) — Funcionamiento interno del agente AI, streaming SSE y sus 10 herramientas reales.
