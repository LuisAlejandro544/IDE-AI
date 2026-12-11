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

Todo el ciclo HTTP y de ejecución de herramientas corre de forma nativa en `mobile_app/rust/src/ai_agent.rs`:

- **Almacenamiento de clave**: La API Key ingresada en `SettingsScreen` se guarda cifrada con `flutter_secure_storage` y solo se lee en memoria al enviar la solicitud.
- **Proveedores compatibles con Tool Calling**:
  - **Gemini REST API** (`AiProviderKind::GeminiRest`): Usa `/v1beta/models/{modelo}:generateContent` con `tools.function_declarations`, enviando `functionResponse` en rondas sucesivas y preservando el turno completo del modelo (`thoughtSignature` e `id`) mientras filtra partes internas `thought: true` de la respuesta visible.
  - **OpenAI Compatible** (`AiProviderKind::OpenAiCompatible`): Usa `{base_url}/chat/completions` con `tools` (`type: "function"`), `tool_choice: "auto"` y respuestas `role: "tool"`.

---

## 3. Catálogo de 8 Herramientas Reales

| Herramienta | Propósito | Módulo Rust |
| :--- | :--- | :--- |
| `list_project_structure` | Lista archivos y carpetas (omitiendo carpetas pesadas como `node_modules/` y `.git/`). | `workspace.rs` |
| `read_file_lines` | Lee un archivo con numeración `N \| contenido` y rango `start_line..end_line` acotado. | `snapshots.rs` |
| `create_file` | Crea un nuevo archivo de código (o sobrescribe su contenido) con ruta sanitizada. | `workspace.rs` |
| `edit_file_lines` | Reemplaza exactamente `[start_line..=end_line]` validando límites y devolviendo el contexto editado. | `snapshots.rs` |
| `delete_file` | Elimina un archivo o carpeta dentro del proyecto. | `workspace.rs` |
| `run_terminal` | Ejecuta comandos shell en Alpine Linux + PRoot montando el proyecto en `/workspace`. | `linux_env.rs` |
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
