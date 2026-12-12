# Subsistema AI de AmberCode (`README_AI.md`)

Este documento explica cómo funciona el agente de programación autónomo integrado en **AmberCode IDE**, capaz de inspeccionar proyectos, editar líneas exactas, ejecutar comandos en Linux real y depurar errores de la vista previa.

---

## 1. Filosofía: Agente Autónomo con Herramientas Reales

En lugar de limitarse a sugerir texto plano o reescribir todo el proyecto en cada mensaje, el agente AI en `ai_agent.rs` ejecuta un bucle de **Function / Tool Calling** de hasta **10 rondas** por turno:

1. **Inspecciona bajo demanda** la estructura del proyecto y lee solo los rangos de líneas que necesita (ahorrando tokens).
2. **Aplica cambios precisos en disco** (crear archivos nuevos, editar rangos de líneas exactas o eliminar archivos obsoletos).
3. **Ejecuta comandos en Alpine Linux (PRoot)** dentro de `/workspace` para instalar dependencias, correr scripts o validar sintaxis.
4. **Lee la consola JavaScript del WebView** e inicia servidores en segundo plano conectados directamente a Preview.
5. **Crea un snapshot automático ("Cápsula del Tiempo")** antes del primer cambio destructivo o de escritura para revertir todo con un toque.

---

## 2. Arquitectura de Comunicación (Rust + BYOK)

Todo el ciclo HTTP y de ejecución de herramientas corre de forma nativa en `mobile_app/rust/src/ai_agent.rs` usando `reqwest` + `rustls` (`ring` con raíces X.509 embebidas `webpki-root-certs`) y captura de panics en `ide_api.rs` para garantizar que cualquier error llegue a la UI:

- **Almacenamiento de clave**: La API Key ingresada en `SettingsScreen` se guarda cifrada con `flutter_secure_storage` y solo se lee en memoria al enviar la solicitud.
- **Proveedores compatibles con Streaming SSE + Tool Calling**:
  - **Gemini REST API** (`AiProviderKind::GeminiRest`): Usa `/v1beta/models/{modelo}:streamGenerateContent?alt=sse` (con respaldo automático `:generateContent`), `tools.function_declarations` y `generationConfig.thinkingConfig` (`thinkingBudget` + `includeThoughts: true` cuando el esfuerzo está activo, con reintento automático si el modelo no soporta `thinkingConfig`), capturando partes `thought: true` como flujo de razonamiento mientras preserva `thoughtSignature` e `id` en vivo hacia Flutter.
  - **NVIDIA NIM** (`AiProviderKind::NvidiaNim`): Usa `https://integrate.api.nvidia.com/v1/chat/completions` con cabecera `Accept: text/event-stream` (o `application/json`), pensado para probar el IDE en APK Debug con límites altos usando tu `NVIDIA_API_KEY` (`nvapi-...`). Integra por defecto **`minimaxai/minimax-m3.1-flash`** (`max_tokens: 16384`, `seed: 0`, `temperature: 1.0`, `top_p: 0.95`, `stream: true`) y transmite en vivo `delta.reasoning_content` / `delta.reasoning` hacia la UI.
  - **OpenAI Compatible** (`AiProviderKind::OpenAiCompatible`): Usa `{base_url}/chat/completions` con `"stream": true`, ensamblando `delta.content`, `delta.reasoning_content` / `delta.reasoning` y `delta.tool_calls` en tiempo real y enviando respuestas `role: "tool"`.
- **Selector de Razonamiento y Pastilla Colapsable (en el chat de AI Studio)**:
  - Permite cambiar al instante entre **`Desactivado` (`Off`)**, **`Bajo` (`Low`)**, **`Medio` (`Medium`)**, **`Alto` (`High`)** y **`Máximo` (`Max`)** antes de cada mensaje.
  - Rust emite los fragmentos de pensamiento en tiempo real vía `AiStreamEventKind::ReasoningDelta` y los consolida en `AiCodingResponse.reasoning_text`.
  - En cada turno de la AI que emita pensamiento, `AiStudioScreen` muestra una **pastilla colapsable** (`Pensando · N car.` durante el streaming / `Razonamiento · N car.` al finalizar) cerrada por defecto que se expande al tocarla en un visor con scroll sin saturar el chat.
  - En **`minimaxai/minimax-m3.1-flash`**, el modelo exige razonamiento activo (`low`, `medium`, `high`, `xhigh`, `max`) y rechaza `"none"`, por lo que Rust mapea automáticamente `Desactivado` al mínimo seguro `"low"` (mostrando un aviso sutil en pantalla) e incluye respaldo automático ante HTTP 400 si otro modelo no acepta algún parámetro opcional.

---

## 3. Catálogo de 10 Herramientas Reales

| Herramienta | Propósito | Módulo Rust |
| :--- | :--- | :--- |
| `list_project_structure` | Lista archivos y carpetas (omitiendo carpetas pesadas como `node_modules/` y `.git/`). | `workspace.rs` |
| `read_file_lines` | Lee un archivo con numeración `N \| contenido` y rango `start_line..end_line` acotado. | `snapshots.rs` |
| `create_file` | Crea un nuevo archivo de código (o sobrescribe su contenido) con ruta sanitizada. | `workspace.rs` |
| `edit_file_lines` | Reemplaza exactamente `[start_line..=end_line]` validando límites y devolviendo el contexto editado. | `snapshots.rs` |
| `delete_file` | Elimina un archivo o carpeta dentro del proyecto. | `workspace.rs` |
| `run_terminal` | Ejecuta comandos shell en Alpine Linux + PRoot montando `/workspace`; detecta prompts (`y/n`) devolviendo `waiting_for_input` y `session_id`. | `linux_env.rs` |
| `send_terminal_input` | Envía `y`, `n`, texto, `CTRL+C` o `CTRL+D` a sesiones interactivas compartidas entre usuario y AI. | `linux_env.rs` |
| `list_terminal_sessions` | Lista sesiones interactivas actualmente abiertas y sus últimas líneas de salida. | `linux_env.rs` |
| `get_preview_console` | Recupera los registros `console.log`, `warn` y `error` recientes de Preview. | `ai_agent.rs` |
| `start_dev_server` | Inicia un servidor en segundo plano (`node`, `python3`, `vite`, etc.) en `127.0.0.1:<puerto>` listo para Preview. | `linux_env.rs` |

---

## 4. Escudo de Seguridad Antimalware, Snapshots y Respaldo por Bloques

Todas las descargas, comandos en `run_terminal` y escrituras de código (`create_file`, `edit_file_lines`) pasan por `mobile_app/rust/src/security_shield.rs` antes de ejecutarse en el proyecto:

1. **Verificación previa con OSV.dev (`OpenSSF Malicious Packages`)**: Consulta `https://api.osv.dev/v1/querybatch` y `/v1/vulns/<id>` para dependencias `npm`, `PyPI` y `Alpine` (incluyendo `package-lock.json` generado en cuarentena).
2. **Escáner local con `yara-x` en Rust puro**: Analiza archivos descargados, archivos comprimidos (`.whl`, `.zip`, `.tar.gz`, `.tgz`), binarios ELF camuflados en código fuente y scripts generados por la AI (`yara-x` oficial en 64 bits; motor puro `aho-corasick` + `regex` con las mismas firmas en ARM 32 bits).
3. **Cuarentena y Bloqueo de Ejecución Automática**: Fuerza `--ignore-scripts` en `npm`, descarga previamente en `.ambercode_quarantine/` para inspeccionar hooks `preinstall`/`install`/`postinstall`/`prepare` y aplica un **Firewall de Comandos** (`curl | sh`, `base64 -d | sh`, reverse shells, URLs directas).

### Política de Decisión (3 Niveles)
- **Limpio (`Clean`)**: Se descarga y ejecuta automáticamente **sin preguntar al usuario**.
- **Advertencia leve (`Warning`)**: Si solo hay avisos moderados/bajos o consulta offline, **se descarga automáticamente** y adjunta un botón informativo en el turno de AI Studio.
- **Alerta / Riesgo (`RequiresConfirmation`)**: Ante malware `MAL-*`, CVE crítica/alta, coincidencia `yara-x`, script oculto de instalación o comando peligroso del Firewall, la AI queda en pausa segura mediante `pending_security_approval` y muestra `SecurityApprovalSheet` para que tú decidas **Bloquear y Rechazar** o **Aceptar Descarga**.

### Snapshots y Respaldo
- **Cápsula del Tiempo automática**: Antes del primer cambio de archivos en un turno, `snapshots::create_project_snapshot` guarda una copia en `.ambercode_snapshots/` para revertir todo con un toque desde `AiStudioScreen` o `SnapshotSheet`.
- **Sanitización de rutas y respaldo `<<<FILE: ...>>>`**: `sanitize_relative_path` bloquea accesos fuera del proyecto, y `parse_ai_file_blocks` mantiene soporte clásico para endpoints sin *tool calling*.
