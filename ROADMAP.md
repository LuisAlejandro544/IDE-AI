# Roadmap de AmberCode IDE

Este documento define la evolución planificada de **AmberCode** para consolidarse como un entorno de desarrollo móvil impulsado por inteligencia artificial (AI), con las capacidades clave de los IDEs modernos con AI de escritorio/PC adaptadas a pantallas táctiles.

---

## Fase 1 — Fundación IDE Web + Motor Rust (Completada)

- [x] **Núcleo nativo en Rust** (`workspace`, `analyzer`, `preview_server`, `ai_agent`) conectado vía `flutter_rust_bridge 2.13.0`.
- [x] **Gestor de proyectos web** con 4 plantillas iniciales, CRUD seguro de archivos/carpetas y exportación a `.zip`.
- [x] **Editor móvil ergonómico** con pestañas abiertas, numeración de líneas, resaltado de sintaxis en Rust y barra de símbolos táctiles.
- [x] **AI Studio (BYOK)** conectado directamente con la API Key del usuario (Gemini REST y endpoints compatibles con OpenAI).
- [x] **Vista Previa en vivo** sobre servidor HTTP local en Tokio (`127.0.0.1`) con captura de `console.log`, `warn` y `error`.
- [x] **Pipeline en la nube (GitHub Actions)** con caché completa para compilar 2 APKs Debug ARM separados (32 y 64 bits).

---

## Fase 2 — Entorno Linux Real, Herramientas AI y Snapshots (Completada)

- [x] **Entorno Linux embebido real (PRoot + Alpine)** para ARM 32 y 64 bits, cumpliendo políticas W^X de Android 10+ y con montaje directo de proyectos en `/workspace`.
- [x] **Terminal Linux táctil (`TerminalScreen`)** con instalación rápida de paquetes (`Node.js + npm`, `Python 3 + pip`, `Git + cURL`, `build-base`) y barra de símbolos.
- [x] **Servidores Linux en segundo plano conectados a Preview**: Lanza `node`, `python3` o `vite` en `127.0.0.1` y pruébalos en el WebView.
- [x] **Agente AI autónomo con 8 herramientas reales (Function Calling)**: Ver estructura, leer líneas numeradas, crear archivos, editar líneas exactas, borrar archivos, ejecutar terminal Linux, consultar consola JS e iniciar servidores dev.
- [x] **Cápsula del Tiempo (Snapshots locales)**: Puntos de restauración automáticos en Rust antes de cada modificación de la AI y reversión con un toque (`SnapshotSheet`).
- [x] **Escudo Antimalware Multicapa**: Verificación previa con **OSV.dev** (`OpenSSF Malicious Packages`), escáner local **`yara-x`** en Rust puro y cuarentena automática (`--ignore-scripts` + Firewall de comandos + auditoría manual en Terminal).
- [x] **Puente Consola Preview -> AI**: Botón "Enviar a AI" desde la consola JavaScript del WebView.

---

## Fase 3 — Flujo Avanzado de Edición y Ecosistema Git (Próxima)

- [ ] **Visor visual de Diffs línea por línea**: Comparar visualmente el antes y después de cada snapshot o cambio de la AI.
- [ ] **Búsqueda global en proyecto**: Buscar y reemplazar en todos los archivos del workspace desde Rust.
- [ ] **Paleta de comandos rápida**: Modal táctil para saltar entre archivos, acciones del editor y comandos Linux frecuentes.
- [ ] **Autocompletado inteligente local**: Sugerencias rápidas de etiquetas HTML, propiedades CSS y símbolos JS/Python.
- [ ] **Integración Git UI sobre Alpine Git**: Botones rápidos para `status`, `commit`, `branch` y `push` con GitHub desde el móvil.

---

## Fase 4 — Streaming, Editor Avanzado, Inspector DOM y Publicación Release

- [x] **Streaming de respuestas AI en tiempo real (SSE)**: Mostrar token a token el texto de la AI y el estado en vivo de cada herramienta conforme se ejecuta.
- [x] **Editor profesional (`re_editor` + `re_highlight`)**: Plegado de código (*folding*), deshacer/rehacer y buscador con reemplazo (Regex/`Aa`) en paleta cálida.
- [x] **Terminal interactiva bidireccional (Usuario y AI)**: Sesiones vivas con soporte para prompts `y/n`, entrada estándar y `CTRL+C`/`CTRL+D`.
- [x] **Soporte NVIDIA NIM y razonamiento visible en chat**: Selector de proveedor Debug para `NVIDIA NIM` (`minimaxai/minimax-m3.1-flash`), control de razonamiento (`Desactivado`, `Bajo`, `Medio`, `Alto`, `Máximo`) y **pastilla colapsable de razonamiento** en tiempo real en AI Studio.
- [ ] **Inspector DOM y Red en Preview**: Pestaña adicional en Vista Previa para inspeccionar peticiones `fetch` y almacenamiento `localStorage`.
- [ ] **Empaquetado Release firmado**: Pipeline adicional de GitHub Actions con firma digital para distribución directa de APKs (por ejemplo en Uptodown y repositorios open source).
