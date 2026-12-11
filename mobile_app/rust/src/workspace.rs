//! Módulo `workspace`: Gestiona los proyectos web locales en el almacenamiento del dispositivo.
//! Su lógica se encarga de:
//! 1. Crear proyectos web desde plantillas HTML/CSS/JS listas para ejecutar.
//! 2. Listar proyectos existentes, leer su árbol de archivos y detectar el lenguaje por extensión.
//! 3. Leer, guardar, crear, renombrar y eliminar archivos o carpetas con sanitización de rutas
//!    para impedir accesos fuera de la carpeta del proyecto (path traversal).

use anyhow::{bail, Context, Result};
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::{Component, Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

pub use crate::api::models::{FileNode, ProjectSummary, WebTemplateKind};

/// Archivo de contexto cargado para enviarlo al agente AI o exportarlo.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProjectFileContent {
    pub relative_path: String,
    pub content: String,
}

#[derive(Debug, Serialize, Deserialize)]
struct ProjectManifest {
    name: String,
    template: String,
    updated_at_ms: i64,
}

fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

/// Convierte un nombre de proyecto en un identificador seguro de carpeta.
pub fn slugify_project_name(name: &str) -> String {
    let mut slug = String::new();
    let mut prev_dash = false;
    for ch in name.trim().chars() {
        if ch.is_ascii_alphanumeric() {
            slug.push(ch.to_ascii_lowercase());
            prev_dash = false;
        } else if !prev_dash && !slug.is_empty() {
            slug.push('-');
            prev_dash = true;
        }
    }
    while slug.ends_with('-') {
        slug.pop();
    }
    if slug.is_empty() {
        format!("web-app-{}", now_ms() % 100000)
    } else {
        slug
    }
}

/// Sanitiza una ruta relativa impidiendo componentes `..` o rutas absolutas.
pub fn sanitize_relative_path(relative: &str) -> Result<PathBuf> {
    let trimmed = relative.trim().trim_start_matches('/');
    if trimmed.is_empty() {
        bail!("La ruta no puede estar vacía");
    }
    let mut clean = PathBuf::new();
    for component in Path::new(trimmed).components() {
        match component {
            Component::Normal(part) => clean.push(part),
            Component::CurDir => {}
            Component::ParentDir | Component::RootDir | Component::Prefix(_) => {
                bail!("Ruta inválida o fuera del proyecto: {}", relative);
            }
        }
    }
    if clean.as_os_str().is_empty() {
        bail!("La ruta sanitizada está vacía");
    }
    Ok(clean)
}

/// Detecta el lenguaje del archivo según su extensión para coloreado de sintaxis.
pub fn detect_language(path: &str) -> String {
    let lower = path.to_ascii_lowercase();
    if lower.ends_with(".html") || lower.ends_with(".htm") {
        "html".to_string()
    } else if lower.ends_with(".css") || lower.ends_with(".scss") {
        "css".to_string()
    } else if lower.ends_with(".js") || lower.ends_with(".mjs") || lower.ends_with(".jsx") {
        "javascript".to_string()
    } else if lower.ends_with(".ts") || lower.ends_with(".tsx") {
        "typescript".to_string()
    } else if lower.ends_with(".json") {
        "json".to_string()
    } else if lower.ends_with(".svg") {
        "svg".to_string()
    } else if lower.ends_with(".md") {
        "markdown".to_string()
    } else if lower.ends_with(".py") {
        "python".to_string()
    } else if lower.ends_with(".sh") || lower.ends_with(".bash") {
        "shell".to_string()
    } else if lower.ends_with(".rs") {
        "rust".to_string()
    } else if lower.ends_with(".yaml") || lower.ends_with(".yml") || lower.ends_with(".toml") {
        "yaml".to_string()
    } else if lower.ends_with(".sql") {
        "sql".to_string()
    } else {
        "plaintext".to_string()
    }
}

/// Crea el directorio raíz de workspaces si aún no existe y siembra un proyecto inicial si está vacío.
pub fn ensure_workspace_root(workspace_root: &Path) -> Result<()> {
    if !workspace_root.exists() {
        fs::create_dir_all(workspace_root)
            .with_context(|| format!("No se pudo crear {}", workspace_root.display()))?;
    }
    let has_projects = fs::read_dir(workspace_root)?
        .filter_map(|e| e.ok())
        .any(|e| e.path().is_dir());
    if !has_projects {
        let _ = create_project(
            workspace_root,
            "Mi Primera App Web",
            WebTemplateKind::InteractiveApp,
        );
    }
    Ok(())
}

/// Crea un nuevo proyecto web con archivos iniciales según la plantilla elegida.
pub fn create_project(
    workspace_root: &Path,
    project_name: &str,
    template: WebTemplateKind,
) -> Result<ProjectSummary> {
    fs::create_dir_all(workspace_root)?;
    let trimmed_name = if project_name.trim().is_empty() {
        "Nueva Web App"
    } else {
        project_name.trim()
    };

    let base_slug = slugify_project_name(trimmed_name);
    let mut id = base_slug.clone();
    let mut suffix = 1u32;
    while workspace_root.join(&id).exists() {
        id = format!("{}-{}", base_slug, suffix);
        suffix += 1;
    }

    let project_dir = workspace_root.join(&id);
    fs::create_dir_all(&project_dir)?;

    let template_label = match template {
        WebTemplateKind::BlankWeb => "Web en Blanco",
        WebTemplateKind::LandingPage => "Landing Moderna",
        WebTemplateKind::InteractiveApp => "App Interactiva",
        WebTemplateKind::CanvasArcade => "Juego Canvas 2D",
    };

    let (index_html, style_css, app_js) = starter_files_for_template(trimmed_name, template);
    fs::write(project_dir.join("index.html"), index_html)?;
    fs::write(project_dir.join("styles.css"), style_css)?;
    fs::write(project_dir.join("app.js"), app_js)?;

    let manifest = ProjectManifest {
        name: trimmed_name.to_string(),
        template: template_label.to_string(),
        updated_at_ms: now_ms(),
    };
    fs::write(
        project_dir.join(".ambercode.json"),
        serde_json::to_string_pretty(&manifest)?,
    )?;

    read_project_summary(&project_dir)
}

/// Lista todos los proyectos ordenados del más reciente al más antiguo.
pub fn list_projects(workspace_root: &Path) -> Result<Vec<ProjectSummary>> {
    ensure_workspace_root(workspace_root)?;
    let mut projects = Vec::new();
    for entry in fs::read_dir(workspace_root)? {
        let entry = entry?;
        let path = entry.path();
        if path.is_dir() {
            if let Ok(summary) = read_project_summary(&path) {
                projects.push(summary);
            }
        }
    }
    projects.sort_by(|a, b| b.updated_at_ms.cmp(&a.updated_at_ms));
    Ok(projects)
}

fn read_project_summary(project_dir: &Path) -> Result<ProjectSummary> {
    let id = project_dir
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("proyecto")
        .to_string();

    let manifest_path = project_dir.join(".ambercode.json");
    let manifest: ProjectManifest = if manifest_path.exists() {
        let raw = fs::read_to_string(&manifest_path)?;
        serde_json::from_str(&raw).unwrap_or(ProjectManifest {
            name: id.clone(),
            template: "Web App".to_string(),
            updated_at_ms: now_ms(),
        })
    } else {
        ProjectManifest {
            name: id.clone(),
            template: "Web App".to_string(),
            updated_at_ms: now_ms(),
        }
    };

    let files = list_project_files(project_dir)?;
    let file_count = files.iter().filter(|f| !f.is_dir).count() as u32;

    Ok(ProjectSummary {
        id,
        name: manifest.name,
        path: project_dir.to_string_lossy().to_string(),
        template: manifest.template,
        file_count,
        updated_at_ms: manifest.updated_at_ms,
    })
}

fn touch_manifest(project_dir: &Path) {
    let manifest_path = project_dir.join(".ambercode.json");
    if let Ok(raw) = fs::read_to_string(&manifest_path) {
        if let Ok(mut manifest) = serde_json::from_str::<ProjectManifest>(&raw) {
            manifest.updated_at_ms = now_ms();
            if let Ok(updated) = serde_json::to_string_pretty(&manifest) {
                let _ = fs::write(&manifest_path, updated);
            }
        }
    }
}

/// Recorre recursivamente los archivos del proyecto ocultando metadatos internos `.ambercode.json`.
pub fn list_project_files(project_dir: &Path) -> Result<Vec<FileNode>> {
    if !project_dir.exists() {
        bail!("El proyecto no existe: {}", project_dir.display());
    }
    let mut nodes = Vec::new();
    collect_files_recursive(project_dir, project_dir, &mut nodes)?;
    nodes.sort_by(|a, b| {
        b.is_dir
            .cmp(&a.is_dir)
            .then_with(|| a.relative_path.to_lowercase().cmp(&b.relative_path.to_lowercase()))
    });
    Ok(nodes)
}

fn collect_files_recursive(
    root: &Path,
    current: &Path,
    out: &mut Vec<FileNode>,
) -> Result<()> {
    for entry in fs::read_dir(current)? {
        let entry = entry?;
        let path = entry.path();
        let name = entry.file_name().to_string_lossy().to_string();
        if name.starts_with('.') {
            continue;
        }
        let rel = path
            .strip_prefix(root)
            .unwrap_or(&path)
            .to_string_lossy()
            .replace('\\', "/");
        let meta = entry.metadata()?;
        let is_dir = meta.is_dir();
        out.push(FileNode {
            relative_path: rel.clone(),
            name,
            is_dir,
            size_bytes: if is_dir {
                0
            } else {
                meta.len().min(u32::MAX as u64) as u32
            },
            language: if is_dir {
                "folder".to_string()
            } else {
                detect_language(&rel)
            },
        });
        if is_dir {
            collect_files_recursive(root, &path, out)?;
        }
    }
    Ok(())
}

/// Lee el contenido UTF-8 de un archivo dentro del proyecto.
pub fn read_file(project_dir: &Path, relative_path: &str) -> Result<String> {
    let clean = sanitize_relative_path(relative_path)?;
    let full = project_dir.join(clean);
    fs::read_to_string(&full)
        .with_context(|| format!("No se pudo leer {}", full.display()))
}

/// Guarda o crea un archivo dentro del proyecto, creando subcarpetas si hace falta.
pub fn write_file(project_dir: &Path, relative_path: &str, content: &str) -> Result<()> {
    let clean = sanitize_relative_path(relative_path)?;
    let full = project_dir.join(clean);
    if let Some(parent) = full.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::write(&full, content)?;
    touch_manifest(project_dir);
    Ok(())
}

/// Crea una carpeta vacía dentro del proyecto.
pub fn create_folder(project_dir: &Path, relative_path: &str) -> Result<()> {
    let clean = sanitize_relative_path(relative_path)?;
    fs::create_dir_all(project_dir.join(clean))?;
    touch_manifest(project_dir);
    Ok(())
}

/// Renombra o mueve un archivo/carpeta dentro del proyecto.
pub fn rename_entry(project_dir: &Path, old_rel: &str, new_rel: &str) -> Result<()> {
    let clean_old = sanitize_relative_path(old_rel)?;
    let clean_new = sanitize_relative_path(new_rel)?;
    let src = project_dir.join(clean_old);
    let dst = project_dir.join(clean_new);
    if let Some(parent) = dst.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::rename(src, dst)?;
    touch_manifest(project_dir);
    Ok(())
}

/// Elimina un archivo o carpeta dentro del proyecto.
pub fn delete_entry(project_dir: &Path, relative_path: &str) -> Result<()> {
    let clean = sanitize_relative_path(relative_path)?;
    let full = project_dir.join(clean);
    if full.is_dir() {
        fs::remove_dir_all(full)?;
    } else if full.exists() {
        fs::remove_file(full)?;
    }
    touch_manifest(project_dir);
    Ok(())
}

/// Elimina un proyecto completo del disco.
pub fn delete_project(project_dir: &Path) -> Result<()> {
    if project_dir.exists() {
        fs::remove_dir_all(project_dir)?;
    }
    Ok(())
}

/// Carga todos los archivos de texto del proyecto (con límite seguro para prompts de AI).
pub fn load_project_context_files(
    project_dir: &Path,
    max_total_chars: usize,
) -> Result<Vec<ProjectFileContent>> {
    let nodes = list_project_files(project_dir)?;
    let mut result = Vec::new();
    let mut used_chars = 0usize;

    for node in nodes {
        if node.is_dir || node.size_bytes > 65_536 {
            continue;
        }
        let lower = node.relative_path.to_ascii_lowercase();
        if lower.starts_with("node_modules/")
            || lower.contains("/node_modules/")
            || lower.starts_with(".git/")
            || lower.starts_with("dist/")
            || lower.starts_with("build/")
            || lower.starts_with("target/")
            || lower.starts_with("__pycache__/")
        {
            continue;
        }
        if let Ok(content) = read_file(project_dir, &node.relative_path) {
            if used_chars + content.len() > max_total_chars {
                break;
            }
            used_chars += content.len();
            result.push(ProjectFileContent {
                relative_path: node.relative_path,
                content,
            });
        }
    }
    Ok(result)
}

fn starter_files_for_template(
    title: &str,
    template: WebTemplateKind,
) -> (String, String, String) {
    match template {
        WebTemplateKind::BlankWeb => (
            format!(
                r##"<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>{title}</title>
  <link rel="stylesheet" href="styles.css" />
</head>
<body>
  <main class="container">
    <h1>{title}</h1>
    <p>Edita index.html, styles.css o app.js para ver tus cambios en vivo.</p>
  </main>
  <script src="app.js"></script>
</body>
</html>
"##
            ),
            r##"* {
  box-sizing: border-box;
  margin: 0;
  padding: 0;
}

body {
  font-family: system-ui, -apple-system, sans-serif;
  background: #121614;
  color: #f4f1ea;
  min-height: 100vh;
  display: grid;
  place-items: center;
  padding: 24px;
}

.container {
  max-width: 560px;
  background: #181e1a;
  border: 1px solid #2a332d;
  border-radius: 16px;
  padding: 28px;
}

h1 {
  color: #f5a623;
  margin-bottom: 12px;
}
"##
            .to_string(),
            r##"console.log("Proyecto en blanco listo.");
"##
            .to_string(),
        ),
        WebTemplateKind::LandingPage => (
            format!(
                r##"<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>{title}</title>
  <link rel="stylesheet" href="styles.css" />
</head>
<body>
  <header class="topbar">
    <span class="brand">{title}</span>
    <button id="ctaBtn" class="btn-primary">Empezar</button>
  </header>

  <section class="hero">
    <p class="eyebrow">Creado desde tu móvil</p>
    <h1>Construye experiencias web rápidas y vibrantes.</h1>
    <p class="subtitle">Una plantilla editorial cálida con paleta ámbar, esmeralda y coral.</p>
    <div class="actions">
      <button id="demoBtn" class="btn-emerald">Probar acción</button>
    </div>
    <p id="statusMsg" class="status"></p>
  </section>

  <script src="app.js"></script>
</body>
</html>
"##
            ),
            r##":root {
  --bg: #121614;
  --surface: #181e1a;
  --text: #f4f1ea;
  --amber: #f5a623;
  --emerald: #2ecc71;
  --coral: #ff6b5b;
}

* { box-sizing: border-box; margin: 0; padding: 0; }

body {
  background: var(--bg);
  color: var(--text);
  font-family: system-ui, -apple-system, sans-serif;
  line-height: 1.5;
}

.topbar {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding: 18px 24px;
  border-bottom: 1px solid #263029;
}

.brand {
  font-weight: 800;
  font-size: 1.1rem;
  color: var(--amber);
}

.hero {
  max-width: 720px;
  margin: 48px auto;
  padding: 0 24px;
}

.eyebrow {
  color: var(--emerald);
  font-weight: 700;
  font-size: 0.85rem;
  margin-bottom: 12px;
}

h1 {
  font-size: clamp(2rem, 6vw, 3.2rem);
  line-height: 1.1;
  margin-bottom: 16px;
}

.subtitle {
  color: #b8c4bc;
  margin-bottom: 24px;
}

button {
  border: none;
  border-radius: 10px;
  padding: 12px 20px;
  font-weight: 700;
  cursor: pointer;
}

.btn-primary { background: var(--amber); color: #121614; }
.btn-emerald { background: var(--emerald); color: #121614; }

.status {
  margin-top: 18px;
  color: var(--coral);
  font-weight: 600;
}
"##
            .to_string(),
            r##"const statusMsg = document.getElementById("statusMsg");
let clicks = 0;

function triggerAction(source) {
  clicks += 1;
  statusMsg.textContent = `Acción #${clicks} ejecutada desde ${source}.`;
  console.log("Interacción registrada:", source, clicks);
}

document.getElementById("ctaBtn").addEventListener("click", () => triggerAction("Cabecera"));
document.getElementById("demoBtn").addEventListener("click", () => triggerAction("Botón Esmeralda"));
"##
            .to_string(),
        ),
        WebTemplateKind::InteractiveApp => (
            format!(
                r##"<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>{title}</title>
  <link rel="stylesheet" href="styles.css" />
</head>
<body>
  <main class="shell">
    <header class="header">
      <h1>{title}</h1>
      <span id="counterBadge" class="count">0 tareas</span>
    </header>

    <form id="taskForm" class="composer">
      <input id="taskInput" type="text" placeholder="Escribe una nueva tarea..." required />
      <button type="submit">Agregar</button>
    </form>

    <ul id="taskList" class="list"></ul>
  </main>
  <script src="app.js"></script>
</body>
</html>
"##
            ),
            r##"* { box-sizing: border-box; margin: 0; padding: 0; }

body {
  font-family: system-ui, -apple-system, sans-serif;
  background: #121614;
  color: #f4f1ea;
  padding: 20px;
}

.shell {
  max-width: 520px;
  margin: 16px auto;
  background: #181e1a;
  border: 1px solid #29332c;
  border-radius: 18px;
  padding: 20px;
}

.header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 18px;
}

.header h1 {
  font-size: 1.25rem;
  color: #f5a623;
}

.count {
  font-size: 0.85rem;
  color: #2ecc71;
  font-weight: 700;
}

.composer {
  display: flex;
  gap: 10px;
  margin-bottom: 16px;
}

.composer input {
  flex: 1;
  background: #121614;
  border: 1px solid #323f36;
  border-radius: 10px;
  padding: 12px;
  color: #f4f1ea;
  font-size: 1rem;
}

.composer button {
  background: #f5a623;
  color: #121614;
  border: none;
  border-radius: 10px;
  padding: 0 18px;
  font-weight: 700;
}

.list {
  list-style: none;
  display: flex;
  flex-direction: column;
  gap: 10px;
}

.item {
  display: flex;
  justify-content: space-between;
  align-items: center;
  background: #202823;
  padding: 12px 14px;
  border-radius: 12px;
}

.item.done span {
  text-decoration: line-through;
  color: #7a8a80;
}

.item button {
  background: #ff6b5b;
  color: #121614;
  border: none;
  border-radius: 8px;
  padding: 6px 10px;
  font-weight: 700;
}
"##
            .to_string(),
            r##"const form = document.getElementById("taskForm");
const input = document.getElementById("taskInput");
const list = document.getElementById("taskList");
const counter = document.getElementById("counterBadge");

let tasks = [
  { text: "Probar vista previa en vivo", done: false },
  { text: "Pedirle mejoras a la AI", done: false },
];

function render() {
  list.innerHTML = "";
  tasks.forEach((task, idx) => {
    const li = document.createElement("li");
    li.className = "item" + (task.done ? " done" : "");
    const label = document.createElement("span");
    label.textContent = task.text;
    label.addEventListener("click", () => {
      tasks[idx].done = !tasks[idx].done;
      render();
    });

    const del = document.createElement("button");
    del.textContent = "Quitar";
    del.addEventListener("click", () => {
      tasks.splice(idx, 1);
      render();
    });

    li.appendChild(label);
    li.appendChild(del);
    list.appendChild(li);
  });
  counter.textContent = `${tasks.length} tareas`;
}

form.addEventListener("submit", (e) => {
  e.preventDefault();
  const value = input.value.trim();
  if (!value) return;
  tasks.unshift({ text: value, done: false });
  input.value = "";
  console.log("Tarea agregada:", value);
  render();
});

render();
"##
            .to_string(),
        ),
        WebTemplateKind::CanvasArcade => (
            format!(
                r##"<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>{title}</title>
  <link rel="stylesheet" href="styles.css" />
</head>
<body>
  <main class="arcade">
    <div class="hud">
      <span>{title}</span>
      <span id="score">Puntos: 0</span>
    </div>
    <canvas id="game" width="360" height="460"></canvas>
    <p class="hint">Toca o arrastra sobre el tablero para atrapar las chispas ámbar.</p>
  </main>
  <script src="app.js"></script>
</body>
</html>
"##
            ),
            r##"* { box-sizing: border-box; margin: 0; padding: 0; }

body {
  background: #121614;
  color: #f4f1ea;
  font-family: system-ui, sans-serif;
  display: flex;
  justify-content: center;
  padding: 16px;
}

.arcade {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 12px;
}

.hud {
  width: 100%;
  display: flex;
  justify-content: space-between;
  font-weight: 700;
  color: #f5a623;
}

canvas {
  background: #181e1a;
  border: 2px solid #2ecc71;
  border-radius: 16px;
  touch-action: none;
}

.hint {
  font-size: 0.85rem;
  color: #b8c4bc;
}
"##
            .to_string(),
            r##"const canvas = document.getElementById("game");
const ctx = canvas.getContext("2d");
const scoreEl = document.getElementById("score");

let paddleX = canvas.width / 2 - 42;
let orb = { x: 180, y: 20, vy: 3.1 };
let score = 0;

function movePaddle(clientX) {
  const rect = canvas.getBoundingClientRect();
  paddleX = Math.max(0, Math.min(canvas.width - 84, clientX - rect.left - 42));
}

canvas.addEventListener("pointermove", (e) => movePaddle(e.clientX));
canvas.addEventListener("pointerdown", (e) => movePaddle(e.clientX));

function loop() {
  ctx.clearRect(0, 0, canvas.width, canvas.height);

  orb.y += orb.vy;
  if (orb.y >= canvas.height - 32 && orb.x >= paddleX && orb.x <= paddleX + 84) {
    score += 10;
    scoreEl.textContent = `Puntos: ${score}`;
    orb = { x: 24 + Math.random() * (canvas.width - 48), y: 20, vy: Math.min(7, orb.vy + 0.15) };
  } else if (orb.y > canvas.height) {
    score = 0;
    scoreEl.textContent = "Puntos: 0";
    orb = { x: 180, y: 20, vy: 3.1 };
  }

  ctx.fillStyle = "#F5A623";
  ctx.beginPath();
  ctx.arc(orb.x, orb.y, 11, 0, Math.PI * 2);
  ctx.fill();

  ctx.fillStyle = "#2ECC71";
  ctx.fillRect(paddleX, canvas.height - 24, 84, 12);

  requestAnimationFrame(loop);
}

loop();
"##
            .to_string(),
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sanitize_blocks_parent_traversal() {
        assert!(sanitize_relative_path("../secrets.txt").is_err());
        assert!(sanitize_relative_path("/etc/passwd").is_ok()); // leading / is stripped safely
        assert!(sanitize_relative_path("src/../../bad.js").is_err());
        assert_eq!(
            sanitize_relative_path("js/app.js").unwrap(),
            PathBuf::from("js/app.js")
        );
    }

    #[test]
    fn create_list_read_write_and_delete_project() {
        let tmp = std::env::temp_dir().join(format!("ambercode_ws_{}", now_ms()));
        let summary = create_project(&tmp, "Demo Web", WebTemplateKind::BlankWeb).unwrap();
        assert_eq!(summary.name, "Demo Web");
        assert_eq!(summary.file_count, 3);

        let proj_path = PathBuf::from(&summary.path);
        write_file(&proj_path, "sub/hello.js", "console.log(1);").unwrap();
        let content = read_file(&proj_path, "sub/hello.js").unwrap();
        assert_eq!(content, "console.log(1);");

        delete_entry(&proj_path, "sub").unwrap();
        assert!(read_file(&proj_path, "sub/hello.js").is_err());

        let _ = fs::remove_dir_all(&tmp);
    }
}
