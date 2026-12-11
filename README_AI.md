# Subsistema AI de AmberCode (`README_AI.md`)

Este documento explica cómo funciona la inteligencia artificial integrada dentro de **AmberCode IDE** para asistir al usuario en la creación y modificación de aplicaciones web desde el móvil.

---

## 1. Filosofía: IDE Móvil Impulsado por AI

Al igual que los entornos de desarrollo modernos con AI en escritorio/PC, la inteligencia artificial en AmberCode no se limita a responder preguntas aisladas en un chat:

1. **Lee el contexto real del proyecto** abierto en el dispositivo.
2. **Genera archivos completos y estructurados** listos para escribirse en disco.
3. **Permite inspeccionar y aplicar cambios en un toque**, recargando automáticamente el editor y la vista previa web.

---

## 2. Arquitectura de Comunicación (Rust + BYOK)

Todo el flujo de red y análisis de respuestas se ejecuta de forma asíncrona en `mobile_app/rust/src/ai_agent.rs`:

- **Almacenamiento de clave**: La API Key ingresada en `SettingsScreen` se guarda cifrada con `flutter_secure_storage` y solo se lee en memoria al enviar una petición.
- **Proveedores compatibles**:
  - **Gemini REST API** (`AiProviderKind::GeminiRest`): Envía peticiones POST a `/v1beta/models/{modelo}:generateContent` con cabecera `x-goog-api-key`.
  - **OpenAI Compatible** (`AiProviderKind::OpenAiCompatible`): Envía peticiones POST a `{base_url}/chat/completions` con cabecera `Authorization: Bearer {api_key}` (compatible con OpenAI, Groq, OpenRouter, DeepSeek u otros endpoints estándar).

---

## 3. Empaquetado de Contexto del Proyecto

Antes de consultar al modelo, `workspace::load_project_context_files` recolecta los archivos de texto del proyecto activo (con un límite seguro de **40,000 caracteres** por petición para evitar desbordar el presupuesto de tokens del usuario) y `ai_agent.rs` envía junto con la instrucción actual:

- El historial previo de conversación de ese proyecto (`chat_history`), normalizado con un límite de turnos y caracteres para mantener continuidad entre mensajes sin desperdiciar tokens.
- La ruta del archivo abierto actualmente en el Editor (`active_file_path`).
- El contenido actual de los archivos del proyecto (`index.html`, `styles.css`, `app.js`, etc.).
- La instrucción en lenguaje natural escrita por el usuario en `AiStudioScreen`.

---

## 4. Formato de Salida Estructurada y Aplicación Segura

El *system prompt* integrado instruye al modelo a responder en español y envolver cada archivo generado o editado con delimitadores deterministas:

```text
<<<FILE: ruta/del/archivo.ext>>>
(contenido completo del archivo)
<<<END_FILE>>>
```

Luego, `parse_ai_file_blocks` en Rust:
1. Separa el texto explicativo de los bloques de código.
2. Produce una lista de `ProposedFileChange { relative_path, content }`.
3. En Flutter (`AiStudioScreen`), el usuario puede abrir cualquier archivo propuesto en un modal de lectura antes de aprobarlo, o pulsar **"Aplicar al Proyecto"** (`apply_ai_file_changes_cmd`).
4. Al aplicar, Rust sanitiza cada ruta con `sanitize_relative_path` (impidiendo escrituras fuera de la carpeta del proyecto), actualiza los archivos en disco, refresca las pestañas abiertas en el Editor y reinicia/recarga el servidor HTTP local de Vista Previa.
