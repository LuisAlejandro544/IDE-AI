//! Módulo `api::ide_api`: Fachada FFI pública expuesta a Flutter mediante `flutter_rust_bridge`.
//! Cada función aquí es traducida automáticamente a métodos tipados en Dart para que la interfaz
//! móvil opere de forma asíncrona sobre el motor Rust sin bloquear la UI.

use std::path::PathBuf;
use std::sync::Arc;

use crate::ai_agent::{
    apply_proposed_changes, execute_ai_request, execute_ai_request_stream,
    resolve_ai_security_approval, resolve_ai_security_approval_stream,
};
use crate::analyzer::{diagnose_code, highlight_code};
use crate::api::models::{
    AiCodingRequest, AiCodingResponse, AiStreamEvent, CodeDiagnostic, FileNode,
    LinuxBackgroundServer, LinuxCommandResult, LinuxStatus, ProjectSummary, ProposedFileChange,
    SecurityScanReport, SnapshotSummary, TerminalSessionStatus, TerminalStreamEvent, TokenSpan,
    WebTemplateKind,
};
use crate::frb_generated::StreamSink;
use crate::linux_env::{
    configure_linux_runtime, get_linux_status, install_alpine_rootfs_from_tarball,
    list_active_terminal_sessions, list_linux_background_servers, read_linux_server_logs,
    run_linux_command, send_terminal_session_input, start_interactive_terminal_session,
    start_linux_background_server, stop_linux_background_server, stop_terminal_session,
};
use crate::preview_server::start_or_update_preview_server;
use crate::security_shield::scan_project_security;
use crate::snapshots::{
    create_project_snapshot, list_project_snapshots, restore_project_snapshot,
};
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

fn panic_payload_message(err: Box<dyn std::any::Any + Send>) -> String {
    if let Some(s) = err.downcast_ref::<&str>() {
        (*s).to_string()
    } else if let Some(s) = err.downcast_ref::<String>() {
        s.clone()
    } else {
        "Fallo inesperado (panic) en el hilo nativo Rust.".to_string()
    }
}

pub fn stream_ai_coding_request_cmd(request: AiCodingRequest, sink: StreamSink<AiStreamEvent>) {
    std::thread::spawn(move || {
        let emitter: Arc<dyn Fn(AiStreamEvent) + Send + Sync> =
            Arc::new(move |ev: AiStreamEvent| {
                let _ = sink.add(ev);
            });
        let err_emitter = Arc::clone(&emitter);
        let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(move || {
            let _ = execute_ai_request_stream(request, emitter);
        }));
        if let Err(payload) = outcome {
            err_emitter(AiStreamEvent {
                kind: crate::api::models::AiStreamEventKind::Error,
                text: format!(
                    "Error interno del motor Rust: {}",
                    panic_payload_message(payload)
                ),
                tool_name: None,
                tool_args_summary: None,
                tool_log: None,
                touched_files: Vec::new(),
                final_response: None,
            });
        }
    });
}

pub fn resolve_ai_security_approval_cmd(
    approval_id: String,
    approved: bool,
) -> Result<AiCodingResponse, String> {
    resolve_ai_security_approval(approval_id, approved).map_err(|e| e.to_string())
}

pub fn resolve_ai_security_approval_stream_cmd(
    approval_id: String,
    approved: bool,
    sink: StreamSink<AiStreamEvent>,
) {
    std::thread::spawn(move || {
        let emitter: Arc<dyn Fn(AiStreamEvent) + Send + Sync> =
            Arc::new(move |ev: AiStreamEvent| {
                let _ = sink.add(ev);
            });
        let err_emitter = Arc::clone(&emitter);
        let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(move || {
            let _ = resolve_ai_security_approval_stream(approval_id, approved, emitter);
        }));
        if let Err(payload) = outcome {
            err_emitter(AiStreamEvent {
                kind: crate::api::models::AiStreamEventKind::Error,
                text: format!(
                    "Error interno del motor Rust: {}",
                    panic_payload_message(payload)
                ),
                tool_name: None,
                tool_args_summary: None,
                tool_log: None,
                touched_files: Vec::new(),
                final_response: None,
            });
        }
    });
}

pub fn scan_project_security_cmd(project_dir: String) -> Result<SecurityScanReport, String> {
    scan_project_security(&PathBuf::from(project_dir)).map_err(|e| e.to_string())
}

pub fn apply_ai_file_changes_cmd(
    project_dir: String,
    changes: Vec<ProposedFileChange>,
) -> Result<u32, String> {
    apply_proposed_changes(&project_dir, &changes).map_err(|e| e.to_string())
}

pub fn configure_linux_runtime_cmd(
    native_lib_dir: String,
    files_dir: String,
    is_64_bit: bool,
) -> LinuxStatus {
    configure_linux_runtime(native_lib_dir, files_dir, is_64_bit);
    get_linux_status()
}

pub fn get_linux_status_cmd() -> LinuxStatus {
    get_linux_status()
}

pub fn install_linux_rootfs_cmd(files_dir: String, tarball_path: String) -> Result<LinuxStatus, String> {
    install_alpine_rootfs_from_tarball(&PathBuf::from(files_dir), &PathBuf::from(tarball_path))
        .map_err(|e| e.to_string())?;
    Ok(get_linux_status())
}

pub fn run_linux_command_cmd(
    project_dir: String,
    command: String,
    timeout_secs: u32,
) -> Result<LinuxCommandResult, String> {
    run_linux_command(&PathBuf::from(project_dir), &command, timeout_secs)
        .map_err(|e| e.to_string())
}

pub fn start_terminal_session_cmd(
    project_dir: String,
    command: String,
    sink: StreamSink<TerminalStreamEvent>,
) {
    let sink_arc = Arc::new(sink);
    let err_sink = Arc::clone(&sink_arc);
    let event_sink = Arc::clone(&sink_arc);
    if let Err(err) = start_interactive_terminal_session(
        &PathBuf::from(project_dir),
        &command,
        move |ev| {
            let _ = event_sink.add(ev);
        },
    ) {
        let _ = err_sink.add(TerminalStreamEvent {
            session_id: String::new(),
            chunk: format!("{}\n", err),
            is_stderr: true,
            waiting_for_input: false,
            is_finished: true,
            exit_code: Some(1),
            duration_ms: 0,
        });
    }
}

pub fn send_terminal_input_cmd(
    session_id: String,
    input: String,
    append_newline: bool,
) -> Result<TerminalSessionStatus, String> {
    send_terminal_session_input(&session_id, &input, append_newline, 250)
        .map_err(|e| e.to_string())
}

pub fn stop_terminal_session_cmd(session_id: String) -> Result<(), String> {
    stop_terminal_session(&session_id).map_err(|e| e.to_string())
}

pub fn list_active_terminal_sessions_cmd() -> Vec<TerminalSessionStatus> {
    list_active_terminal_sessions()
}

pub fn start_linux_server_cmd(
    project_dir: String,
    command: String,
    port: u32,
) -> Result<LinuxBackgroundServer, String> {
    start_linux_background_server(&PathBuf::from(project_dir), &command, port)
        .map_err(|e| e.to_string())
}

pub fn list_linux_servers_cmd() -> Vec<LinuxBackgroundServer> {
    list_linux_background_servers()
}

pub fn stop_linux_server_cmd(server_id: String) -> Result<(), String> {
    stop_linux_background_server(&server_id).map_err(|e| e.to_string())
}

pub fn read_linux_server_logs_cmd(server_id: String) -> Result<String, String> {
    read_linux_server_logs(&server_id).map_err(|e| e.to_string())
}

pub fn create_snapshot_cmd(project_dir: String, label: String) -> Result<SnapshotSummary, String> {
    create_project_snapshot(&PathBuf::from(project_dir), &label).map_err(|e| e.to_string())
}

pub fn list_snapshots_cmd(project_dir: String) -> Result<Vec<SnapshotSummary>, String> {
    list_project_snapshots(&PathBuf::from(project_dir)).map_err(|e| e.to_string())
}

pub fn restore_snapshot_cmd(project_dir: String, snapshot_id: String) -> Result<u32, String> {
    restore_project_snapshot(&PathBuf::from(project_dir), &snapshot_id).map_err(|e| e.to_string())
}
