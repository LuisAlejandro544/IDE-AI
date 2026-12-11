# Roadmap de AmberCode IDE

Este documento define la evolución planificada de **AmberCode** para consolidarse como un entorno de desarrollo móvil impulsado por inteligencia artificial (AI), con las capacidades clave de los IDEs modernos con AI de escritorio/PC adaptadas a pantallas táctiles.

---

## Fase 1 — Fundación IDE Web + Motor Rust (Completada / Base Actual)

- [x] **Núcleo nativo en Rust** (`workspace`, `analyzer`, `preview_server`, `ai_agent`) conectado vía `flutter_rust_bridge 2.13.0`.
- [x] **Gestor de proyectos web** con 4 plantillas iniciales, CRUD seguro de archivos/carpetas y exportación a `.zip`.
- [x] **Editor móvil ergonómico** con pestañas abiertas, numeración de líneas, resaltado de sintaxis en Rust y barra de símbolos táctiles.
- [x] **AI Studio (BYOK)** conectado directamente con la API Key del usuario (Gemini REST y endpoints compatibles con OpenAI) y aplicación directa de archivos generados.
- [x] **Vista Previa en vivo** sobre servidor HTTP local en Tokio (`127.0.0.1`) con captura de `console.log`, `warn` y `error`.
- [x] **Pipeline en la nube (GitHub Actions)** con caché completa para compilar `app-debug.apk` en arquitecturas Android de 32 y 64 bits.

---

## Fase 2 — Flujo Profesional de Código y Diffs (Próxima)

- [ ] **Visor de Diffs línea por línea**: Comparar cambios propuestos por la AI antes de aplicarlos (aceptar o rechazar por archivo o bloque).
- [ ] **Historial de Deshacer/Rehacer y Snapshots locales**: Puntos de restauración automáticos en Rust antes de cada modificación de la AI.
- [ ] **Búsqueda global en proyecto**: Buscar y reemplazar en todos los archivos del workspace desde Rust.
- [ ] **Paleta de comandos rápida**: Modal táctil para saltar entre archivos, acciones del editor y prompts frecuentes.
- [ ] **Autocompletado inteligente local**: Sugerencias rápidas de etiquetas HTML, propiedades CSS y símbolos JS sin esperar a la red.

---

## Fase 3 — Control de Versiones y Ecosistema Web Avanzado

- [ ] **Integración Git móvil en Rust**: Inicializar repositorios, ver estado (`status`), crear commits, manejar ramas y sincronizar con GitHub desde el teléfono.
- [ ] **Soporte TypeScript / JSX con compilación local rápida**: Transpilación directa en Rust o WebAssembly para proyectos web modernos.
- [ ] **Inspector DOM y Red en Preview**: Pestaña adicional en Vista Previa para inspeccionar peticiones `fetch` y almacenamiento `localStorage`.
- [ ] **Importar proyectos externos**: Abrir carpetas `.zip` o clonar repositorios públicos directamente al workspace.

---

## Fase 4 — Agente AI Autónomo y Publicación Release

- [ ] **Agente AI multi-paso con herramientas locales**: Permitir que la AI lea archivos bajo demanda, detecte errores en `diagnose_code` y lea los logs de la consola WebView para autocorregir bugs.
- [ ] **Streaming de respuestas AI en tiempo real**: Mostrar la explicación y escritura progresiva de código mientras responde el modelo.
- [ ] **Empaquetado Release firmado**: Pipeline adicional de GitHub Actions con firma digital para distribución directa de APKs (por ejemplo en Uptodown y repositorios de terceros).
