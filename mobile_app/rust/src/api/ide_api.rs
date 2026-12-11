//! Módulo `api::ide_api`: Fachada FFI pública expuesta a Flutter mediante `flutter_rust_bridge`.
//! Cada función aquí es traducida automáticamente a métodos tipados en Dart para que la interfaz
//! móvil opere de forma asíncrona sobre el motor Rust sin bloquear la UI.

use std::path::PathBuf;

use crate::ai_agent::{apply_proposed_changes, execute_ai_request};
use crate::analyzer::{diagnose_code, highlight_code};
use crate::api::models::{
    AiCodingRequest, AiCodingResponse, CodeDiagnostic, FileNode, ProjectSummary,
    ProposedFileChange, TokenSpan, WebTemplateKind,
};
use crate::preview_server::start_or_update_preview_server;
use crate::workspace::{
    create_folder, create_project, delete_entry, delete_project, list_project_files,
    list_projects, read_file, rename_entry, write_file,
};

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

pub fn list_projects_cmd(workspace_root: String) -> Result<Vec<ProjectSummary>, String> {
    list_projects(&PathBuf::from(workspace_root)).map_err(|e| e.to_string())
}

pub fn create_project_cmd(
    workspace_root: String,
    project_name: String,
    template: WebTemplateKind,
) -> Result<ProjectSummary, String> {
    create_project(&PathBuf::from(workspace_root), &project_name, template)
        .map_err(|e| e.to_string())
}

pub fn delete_project_cmd(project_dir: String) -> Result<(), String> {
    delete_project(&PathBuf::from(project_dir)).map_err(|e| e.to_string())
}

pub fn list_project_files_cmd(project_dir: String) -> Result<Vec<FileNode>, String> {
    list_project_files(&PathBuf::from(project_dir)).map_err(|e| e.to_string())
}

pub fn read_project_file_cmd(project_dir: String, relative_path: String) -> Result<String, String> {
    read_file(&PathBuf::from(project_dir), &relative_path).map_err(|e| e.to_string())
}

pub fn write_project_file_cmd(
    project_dir: String,
    relative_path: String,
    content: String,
) -> Result<(), String> {
    write_file(&PathBuf::from(project_dir), &relative_path, &content).map_err(|e| e.to_string())
}

pub fn create_project_folder_cmd(
    project_dir: String,
    relative_path: String,
) -> Result<(), String> {
    create_folder(&PathBuf::from(project_dir), &relative_path).map_err(|e| e.to_string())
}

pub fn rename_project_entry_cmd(
    project_dir: String,
    old_path: String,
    new_path: String,
) -> Result<(), String> {
    rename_entry(&PathBuf::from(project_dir), &old_path, &new_path).map_err(|e| e.to_string())
}

pub fn delete_project_entry_cmd(project_dir: String, relative_path: String) -> Result<(), String> {
    delete_entry(&PathBuf::from(project_dir), &relative_path).map_err(|e| e.to_string())
}

#[flutter_rust_bridge::frb(sync)]
pub fn highlight_source_code(source: String, language: String) -> Vec<TokenSpan> {
    highlight_code(&source, &language)
}

#[flutter_rust_bridge::frb(sync)]
pub fn diagnose_source_code(source: String, language: String) -> Vec<CodeDiagnostic> {
    diagnose_code(&source, &language)
}

pub fn start_preview_server_cmd(project_dir: String) -> Result<String, String> {
    start_or_update_preview_server(&PathBuf::from(project_dir)).map_err(|e| e.to_string())
}

pub fn run_ai_coding_request_cmd(request: AiCodingRequest) -> Result<AiCodingResponse, String> {
    execute_ai_request(request).map_err(|e| e.to_string())
}

pub fn apply_ai_file_changes_cmd(
    project_dir: String,
    changes: Vec<ProposedFileChange>,
) -> Result<u32, String> {
    apply_proposed_changes(&project_dir, &changes).map_err(|e| e.to_string())
}
