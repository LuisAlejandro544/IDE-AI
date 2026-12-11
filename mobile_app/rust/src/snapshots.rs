//! Módulo `snapshots`: Sistema de "Cápsula del Tiempo" y edición precisa por líneas.
//! Su lógica permite:
//! 1. Leer archivos con numeración de líneas y rangos acotados para herramientas AI.
//! 2. Editar exactamente líneas específicas (`start_line`..`end_line`) validando límites.
//! 3. Crear y restaurar snapshots automáticos del proyecto en `.ambercode_snapshots/`
//!    antes de que la AI realice modificaciones, permitiendo revertir cambios con un toque.

use anyhow::{bail, Context, Result};
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::fs;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

pub use crate::api::models::SnapshotSummary;
use crate::workspace::{list_project_files, read_file, sanitize_relative_path, write_file};

const SNAPSHOT_DIR_NAME: &str = ".ambercode_snapshots";
const MAX_SNAPSHOTS_PER_PROJECT: usize = 20;
const MAX_SNAPSHOT_FILE_BYTES: u32 = 512 * 1024;

#[derive(Debug, Serialize, Deserialize)]
struct SnapshotRecord {
    id: String,
    label: String,
    created_at_ms: i64,
    files: Vec<SnapshotFileEntry>,
}

#[derive(Debug, Serialize, Deserialize)]
struct SnapshotFileEntry {
    relative_path: String,
    content: String,
}

fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

fn should_skip_for_snapshot(relative_path: &str) -> bool {
    let lower = relative_path.to_ascii_lowercase();
    lower.starts_with("node_modules/")
        || lower.contains("/node_modules/")
        || lower.starts_with(".git/")
        || lower.starts_with("dist/")
        || lower.starts_with("build/")
        || lower.starts_with("target/")
        || lower.starts_with("__pycache__/")
        || lower.contains("/__pycache__/")
}

/// Lee un archivo del proyecto devolviendo líneas numeradas (`N | contenido`) en un rango opcional.
pub fn read_file_with_lines(
    project_dir: &Path,
    relative_path: &str,
    start_line: Option<u32>,
    end_line: Option<u32>,
) -> Result<String> {
    let content = read_file(project_dir, relative_path)?;
    let lines: Vec<&str> = content.lines().collect();
    let total = lines.len();

    if total == 0 {
        return Ok(format!(
            "Archivo '{}' (0 líneas, vacío).",
            relative_path
        ));
    }

    let start = start_line.unwrap_or(1).max(1) as usize;
    if start > total {
        bail!(
            "La línea inicial {} supera el total de {} líneas en '{}'.",
            start,
            total,
            relative_path
        );
    }

    let default_end = (start + 399).min(total);
    let end = end_line
        .map(|e| (e as usize).max(start).min(total))
        .unwrap_or(default_end);

    let mut out = format!(
        "Archivo: {} (mostrando líneas {}-{} de {})\n",
        relative_path, start, end, total
    );
    for (idx, line) in lines[start - 1..end].iter().enumerate() {
        out.push_str(&format!("{:>4} | {}\n", start + idx, line));
    }
    if end < total && end_line.is_none() {
        out.push_str(&format!(
            "... ({} líneas restantes; usa start_line/end_line para leer más)\n",
            total - end
        ));
    }
    Ok(out)
}

/// Reemplaza exactamente el rango de líneas 1-indexado `[start_line..=end_line]` en un archivo.
/// Si `start_line == total_lines + 1`, permite añadir líneas al final del archivo.
pub fn edit_file_exact_lines(
    project_dir: &Path,
    relative_path: &str,
    start_line: u32,
    end_line: u32,
    new_content: &str,
) -> Result<String> {
    if start_line == 0 {
        bail!("start_line debe ser >= 1 (numeración basada en 1).");
    }
    if end_line < start_line {
        bail!(
            "Rango inválido: end_line ({}) no puede ser menor que start_line ({}).",
            end_line,
            start_line
        );
    }

    let clean_rel = sanitize_relative_path(relative_path)?;
    let existing = read_file(project_dir, relative_path)?;
    let _had_trailing_newline = existing.ends_with('\n');
    let mut lines: Vec<String> = existing.lines().map(|l| l.to_string()).collect();
    let total = lines.len();

    let s = start_line as usize;
    let e = end_line as usize;

    if s > total + 1 {
        bail!(
            "start_line ({}) fuera de rango: '{}' solo tiene {} líneas.",
            s,
            relative_path,
            total
        );
    }

    let replacement_lines: Vec<String> = if new_content.is_empty() {
        Vec::new()
    } else {
        new_content
            .replace("\r\n", "\n")
            .trim_end_matches('\n')
            .split('\n')
            .map(|l| l.to_string())
            .collect()
    };

    let replace_start = s - 1;
    let replace_end = e.min(total);
    let removed_count = replace_end.saturating_sub(replace_start);
    let inserted_count = replacement_lines.len();

    lines.splice(replace_start..replace_end, replacement_lines);

    let mut updated = lines.join("\n");
    if !updated.is_empty() && !updated.ends_with('\n') {
        updated.push('\n');
    }

    let rel_str = clean_rel.to_string_lossy().replace('\\', "/");
    write_file(project_dir, &rel_str, &updated)?;

    let ctx_start = replace_start.saturating_sub(2);
    let ctx_end = (replace_start + inserted_count + 2).min(lines.len());
    let mut summary = format!(
        "Editado '{}': reemplazadas {} línea(s) ({}-{}) por {} línea(s). Total actual: {} líneas.\nContexto resultante:\n",
        rel_str,
        removed_count,
        start_line,
        end_line.min(total.max(1) as u32),
        inserted_count,
        lines.len()
    );
    for (idx, line) in lines[ctx_start..ctx_end].iter().enumerate() {
        summary.push_str(&format!("{:>4} | {}\n", ctx_start + idx + 1, line));
    }
    Ok(summary)
}

/// Guarda un snapshot del estado actual del proyecto en `.ambercode_snapshots/`.
pub fn create_project_snapshot(project_dir: &Path, label: &str) -> Result<SnapshotSummary> {
    if !project_dir.exists() {
        bail!("El proyecto no existe: {}", project_dir.display());
    }
    let snap_dir = project_dir.join(SNAPSHOT_DIR_NAME);
    fs::create_dir_all(&snap_dir)?;

    let nodes = list_project_files(project_dir)?;
    let mut files = Vec::new();
    for node in nodes {
        if node.is_dir || node.size_bytes > MAX_SNAPSHOT_FILE_BYTES {
            continue;
        }
        if should_skip_for_snapshot(&node.relative_path) {
            continue;
        }
        if let Ok(content) = read_file(project_dir, &node.relative_path) {
            files.push(SnapshotFileEntry {
                relative_path: node.relative_path,
                content,
            });
        }
    }

    let ts = now_ms();
    let id = format!("snap_{}", ts);
    let clean_label = if label.trim().is_empty() {
        "Punto de restauración".to_string()
    } else {
        label.trim().chars().take(80).collect()
    };

    let record = SnapshotRecord {
        id: id.clone(),
        label: clean_label.clone(),
        created_at_ms: ts,
        files,
    };

    let json = serde_json::to_string(&record)?;
    fs::write(snap_dir.join(format!("{}.json", id)), json)?;
    prune_old_snapshots(&snap_dir);

    Ok(SnapshotSummary {
        id,
        label: clean_label,
        file_count: record.files.len() as u32,
        created_at_ms: ts,
    })
}

fn prune_old_snapshots(snap_dir: &Path) {
    let Ok(entries) = fs::read_dir(snap_dir) else {
        return;
    };
    let mut paths: Vec<_> = entries
        .filter_map(|e| e.ok())
        .map(|e| e.path())
        .filter(|p| p.extension().and_then(|s| s.to_str()) == Some("json"))
        .collect();
    if paths.len() <= MAX_SNAPSHOTS_PER_PROJECT {
        return;
    }
    paths.sort();
    let remove_count = paths.len() - MAX_SNAPSHOTS_PER_PROJECT;
    for path in paths.into_iter().take(remove_count) {
        let _ = fs::remove_file(path);
    }
}

/// Lista todos los snapshots disponibles ordenados del más reciente al más antiguo.
pub fn list_project_snapshots(project_dir: &Path) -> Result<Vec<SnapshotSummary>> {
    let snap_dir = project_dir.join(SNAPSHOT_DIR_NAME);
    if !snap_dir.exists() {
        return Ok(Vec::new());
    }
    let mut out = Vec::new();
    for entry in fs::read_dir(&snap_dir)? {
        let entry = entry?;
        let path = entry.path();
        if path.extension().and_then(|s| s.to_str()) != Some("json") {
            continue;
        }
        if let Ok(raw) = fs::read_to_string(&path) {
            if let Ok(rec) = serde_json::from_str::<SnapshotRecord>(&raw) {
                out.push(SnapshotSummary {
                    id: rec.id,
                    label: rec.label,
                    file_count: rec.files.len() as u32,
                    created_at_ms: rec.created_at_ms,
                });
            }
        }
    }
    out.sort_by(|a, b| b.created_at_ms.cmp(&a.created_at_ms));
    Ok(out)
}

/// Restaura un snapshot previo, reescribiendo sus archivos y eliminando archivos fuente agregados después.
pub fn restore_project_snapshot(project_dir: &Path, snapshot_id: &str) -> Result<u32> {
    let clean_id = sanitize_relative_path(snapshot_id)?;
    let snap_file = project_dir
        .join(SNAPSHOT_DIR_NAME)
        .join(format!("{}.json", clean_id.to_string_lossy()));

    if !snap_file.exists() {
        bail!("No se encontró el snapshot '{}'.", snapshot_id);
    }

    let raw = fs::read_to_string(&snap_file)
        .with_context(|| format!("No se pudo leer el snapshot {}", snap_file.display()))?;
    let record: SnapshotRecord = serde_json::from_str(&raw)?;

    let expected_paths: HashSet<String> = record
        .files
        .iter()
        .map(|f| f.relative_path.clone())
        .collect();

    // Elimina archivos de código que se hayan creado después del snapshot (respetando node_modules/dist/.git).
    if let Ok(current_nodes) = list_project_files(project_dir) {
        for node in current_nodes {
            if node.is_dir || should_skip_for_snapshot(&node.relative_path) {
                continue;
            }
            if !expected_paths.contains(&node.relative_path) {
                let _ = crate::workspace::delete_entry(project_dir, &node.relative_path);
            }
        }
    }

    let mut restored_count = 0u32;
    for entry in &record.files {
        write_file(project_dir, &entry.relative_path, &entry.content)?;
        restored_count += 1;
    }

    Ok(restored_count)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::workspace::{create_project, WebTemplateKind};

    #[test]
    fn edits_exact_line_range_preserving_rest_of_file() {
        let tmp = std::env::temp_dir().join(format!("amber_edit_{}", now_ms()));
        let summary = create_project(&tmp, "EditTest", WebTemplateKind::BlankWeb).unwrap();
        let proj = Path::new(&summary.path);
        write_file(proj, "demo.js", "line1\nline2\nline3\nline4\n").unwrap();

        let report = edit_file_exact_lines(proj, "demo.js", 2, 3, "new2\nnew2b\nnew3").unwrap();
        assert!(report.contains("Editado 'demo.js'"));
        let updated = read_file(proj, "demo.js").unwrap();
        assert_eq!(updated, "line1\nnew2\nnew2b\nnew3\nline4\n");

        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn rejects_invalid_line_range() {
        let tmp = std::env::temp_dir().join(format!("amber_edit_err_{}", now_ms()));
        let summary = create_project(&tmp, "ErrTest", WebTemplateKind::BlankWeb).unwrap();
        let proj = Path::new(&summary.path);
        write_file(proj, "a.js", "one\ntwo\n").unwrap();

        assert!(edit_file_exact_lines(proj, "a.js", 0, 1, "x").is_err());
        assert!(edit_file_exact_lines(proj, "a.js", 3, 2, "x").is_err());
        assert!(edit_file_exact_lines(proj, "a.js", 10, 10, "x").is_err());

        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn creates_and_restores_project_snapshot() {
        let tmp = std::env::temp_dir().join(format!("amber_snap_{}", now_ms()));
        let summary = create_project(&tmp, "SnapTest", WebTemplateKind::BlankWeb).unwrap();
        let proj = Path::new(&summary.path);
        write_file(proj, "app.js", "const v = 1;\n").unwrap();

        let snap = create_project_snapshot(proj, "Antes de AI").unwrap();
        write_file(proj, "app.js", "const v = 999;\n").unwrap();
        write_file(proj, "extra.js", "console.log('extra');\n").unwrap();

        let restored = restore_project_snapshot(proj, &snap.id).unwrap();
        assert!(restored >= 1);
        assert_eq!(read_file(proj, "app.js").unwrap(), "const v = 1;\n");
        assert!(read_file(proj, "extra.js").is_err());

        let _ = fs::remove_dir_all(&tmp);
    }
}
