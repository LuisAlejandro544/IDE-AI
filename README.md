# AmberCode IDE

**AmberCode** es un entorno de desarrollo móvil impulsado por inteligencia artificial (AI), diseñado para ofrecer en Android una experiencia de programación asistida equivalente a los IDEs modernos con AI de escritorio/PC.

Está pensado para desarrolladores que programan directamente desde su teléfono sin depender de una computadora, combinando una interfaz táctil modular en **Flutter + Dart** con un motor nativo de alto rendimiento en **Rust**.

---

## Visión del Proyecto

- **IDE completo con AI en el móvil**: No es un simple editor de texto, sino un entorno de desarrollo asistido por inteligencia artificial donde tanto el usuario como el agente AI pueden crear, editar, depurar y previsualizar aplicaciones completas.
- **Fase actual (Apps Web)**: Permite construir aplicaciones web (`HTML`, `CSS`, `JavaScript`, `JSON`, `SVG`) desde plantillas listas, editarlas con resaltado de sintaxis en tiempo real, solicitar cambios multi-archivo a la AI y ejecutarlas en vivo con consola JavaScript integrada.
- **Modelo BYOK (Trae tu propia API Key)**: Cada usuario configura su propia clave de API cifrada localmente en su teléfono, asumiendo directamente su propio consumo sin intermediarios ni suscripciones obligatorias.

---

## Stack Tecnológico

| Capa | Tecnología | Rol |
| :--- | :--- | :--- |
| **Interfaz Móvil** | **Flutter** (canal `stable`) + **Dart** | 5 pantallas independientes (`Proyectos`, `Editor`, `AI Studio`, `Preview`, `Ajustes`), barra táctil de símbolos y visor WebView. |
| **Motor Nativo** | **Rust** (canal `stable`) | Gestión de proyectos y archivos locales, tokenizador/analizador de sintaxis, cliente HTTP AI (`reqwest` + `rustls`) y servidor HTTP local (`tokio`). |
| **Puente FFI** | `flutter_rust_bridge` `2.13.0` + `cargo-ndk` | Comunicación tipada asíncrona y síncrona entre Dart y Rust para Android ARM de **32 y 64 bits**. |
| **Seguridad Local** | `flutter_secure_storage` `11.x` | Almacenamiento cifrado en dispositivo (Android Keystore) para la API Key del usuario. |
| **CI/CD en la Nube** | GitHub Actions + scripts `.sh` | Compilación automática de 2 **APKs Debug** separados (`arm64-v8a` y `armeabi-v7a`) con caché de Flutter, Rust/Cargo y Gradle sin necesidad de PC. |

---

## Pantallas Principales

- **Hub Principal (`Proyectos` y `Ajustes`)**:
  1. **Proyectos**: Centro de proyectos con búsqueda, plantillas iniciales (*App Interactiva*, *Landing Moderna*, *Juego Canvas 2D*, *Web en Blanco*) y exportación a `.zip`.
  2. **Ajustes y API Key**: Bóveda local para elegir proveedor (`Gemini API` u `OpenAI / Compatible`), clave personal, modelo y preferencias del editor.
- **Dentro de un Proyecto (`Editor`, `AI Studio` y `Preview`, con botón atrás)**:
  3. **Editor**: Pestañas múltiples, numeración de líneas, coloreado de sintaxis calculado en Rust, diagnósticos estructurales y barra rápida de símbolos (`< > { } ( ) ; = TAB`).
  4. **AI Studio**: Asistente conversacional con memoria del chat previo por proyecto que lee los archivos, genera implementaciones completas y permite revisar o aplicar los cambios con un toque.
  5. **Vista Previa**: Navegador integrado conectado al servidor HTTP local en Rust (`127.0.0.1`), con selector de pantalla (Móvil / Tablet / Completo) y consola JS en vivo.

---

## Compilación Automática (Sin PC)

El repositorio incluye el flujo `.github/workflows/build_android_apk.yml` apoyado en `mobile_app/scripts/`:

- Descarga dependencias de Flutter/Dart y crates de Rust usando caché persistente.
- Genera automáticamente los bindings de `flutter_rust_bridge`.
- Ejecuta `cargo check`, `cargo test`, `flutter analyze` y `flutter test`.
- Compila la librería nativa Rust únicamente para móviles ARM (`arm64-v8a` y `armeabi-v7a`, omitiendo `x86`/`x86_64`).
- Genera y publica 2 artefactos separados listos para descargar e instalar en Android: `ambercode-debug-apk-64bit-arm64-v8a` (`app-arm64-v8a-debug.apk`) y `ambercode-debug-apk-32bit-armeabi-v7a` (`app-armeabi-v7a-debug.apk`).

---

## Documentación Relacionada

- [ROADMAP.md](./ROADMAP.md) — Evolución por fases hacia un IDE móvil completo con capacidades de escritorio.
- [STRUCTURE.md](./STRUCTURE.md) — Árbol completo de archivos y módulos del repositorio.
- [AI_CONTEXT.md](./AI_CONTEXT.md) — Contexto técnico, decisiones de arquitectura y restricciones de diseño.
- [AGENTS.md](./AGENTS.md) — Reglas y convenciones para agentes de programación que trabajen en este código.
- [README_AI.md](./README_AI.md) — Funcionamiento interno del subsistema AI Studio y protocolos soportados.
