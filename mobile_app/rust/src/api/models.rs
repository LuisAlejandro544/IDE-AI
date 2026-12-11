//! Módulo `api::models`: Define los tipos de datos compartidos entre Rust y Flutter.
//! Al residir dentro de `crate::api`, `flutter_rust_bridge` genera automáticamente
//! sus equivalentes exactos en `lib/src/rust/api/models.dart`.

use serde::{Deserialize, Serialize};

/// Plantillas iniciales para crear proyectos web en el dispositivo.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum WebTemplateKind {
    BlankWeb,
    LandingPage,
    InteractiveApp,
    CanvasArcade,
}

/// Resumen de un proyecto para la pantalla principal.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProjectSummary {
    pub id: String,
    pub name: String,
    pub path: String,
    pub template: String,
    pub file_count: u32,
    pub updated_at_ms: i64,
}

/// Nodo de archivo o carpeta en el explorador del proyecto.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FileNode {
    pub relative_path: String,
    pub name: String,
    pub is_dir: bool,
    pub size_bytes: u32,
    pub language: String,
}

/// Categorías de tokens para coloreado de sintaxis en el editor móvil.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum TokenKind {
    Plain,
    Keyword,
    StringLit,
    FunctionName,
    NumberLit,
    Comment,
    TagName,
    AttributeName,
    OperatorSymbol,
}

/// Rango UTF-16 de un token de sintaxis.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TokenSpan {
    pub start_utf16: u32,
    pub end_utf16: u32,
    pub kind: TokenKind,
}

/// Error o advertencia estructural detectado en el código fuente.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CodeDiagnostic {
    pub line: u32,
    pub column: u32,
    pub severity: String,
    pub message: String,
}

/// Proveedores AI compatibles mediante la API Key propia del usuario.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum AiProviderKind {
    GeminiRest,
    OpenAiCompatible,
    NvidiaNim,
}

/// Nivel de esfuerzo de razonamiento configurable directamente desde AI Studio.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum AiReasoningEffort {
    Off,
    Low,
    Medium,
    High,
    Max,
}

/// Mensaje previo de conversación enviado como historial a la AI.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AiChatHistoryMessage {
    pub is_user: bool,
    pub content: String,
}

/// Registro de una llamada a herramienta ejecutada por el agente AI.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AiToolCallLog {
    pub tool_name: String,
    pub arguments_summary: String,
    pub result_summary: String,
    pub success: bool,
    pub duration_ms: u32,
}

/// Petición enviada desde la pantalla AI Studio al motor Rust.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCodingRequest {
    pub provider: AiProviderKind,
    pub api_key: String,
    pub model: String,
    pub base_url: String,
    pub reasoning_effort: AiReasoningEffort,
    pub user_prompt: String,
    pub project_dir: String,
    pub active_file_path: String,
    pub chat_history: Vec<AiChatHistoryMessage>,
    pub console_logs_context: String,
}

/// Archivo completo propuesto por el asistente AI (respaldo si el modelo responde en bloques).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ProposedFileChange {
    pub relative_path: String,
    pub content: String,
}

/// Veredicto del Escudo de Seguridad para instalaciones, descargas y comandos de la AI.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum SecurityVerdict {
    /// Limpio: se descarga o ejecuta automáticamente sin preguntar al usuario.
    Clean,
    /// Advertencia leve (warning): se descarga automáticamente y muestra el aviso informativo.
    Warning,
    /// Riesgo alto (malware `MAL-*` en OSV.dev, match YARA-X, script de instalación oculto o comando peligroso):
    /// queda en cuarentena/bloqueado hasta que el usuario decida aceptarlo o rechazarlo.
    RequiresConfirmation,
}

/// Hallazgo individual reportado por alguna capa del Escudo de Seguridad.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct SecurityFinding {
    pub layer: String,
    pub severity: String,
    pub title: String,
    pub detail: String,
    pub target: String,
}

/// Reporte completo del Escudo de Seguridad (OSV.dev + YARA-X + Cuarentena/Firewall).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SecurityScanReport {
    pub approval_id: String,
    pub verdict: SecurityVerdict,
    pub command: String,
    pub summary: String,
    pub findings: Vec<SecurityFinding>,
    pub packages_checked: Vec<String>,
    pub scanned_files_count: u32,
    pub quarantine_applied: bool,
}

/// Respuesta estructurada del agente AI (incluyendo trazas de herramientas, razonamiento, snapshot y seguridad).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCodingResponse {
    pub explanation: String,
    pub reasoning_text: String,
    pub proposed_files: Vec<ProposedFileChange>,
    pub raw_reply: String,
    pub tool_logs: Vec<AiToolCallLog>,
    pub touched_files: Vec<String>,
    pub snapshot_id: Option<String>,
    pub suggested_preview_url: Option<String>,
    pub pending_security_approval: Option<SecurityScanReport>,
    pub security_warnings: Vec<SecurityFinding>,
}

/// Servidor Linux en segundo plano ejecutándose dentro de PRoot + Alpine.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LinuxBackgroundServer {
    pub id: String,
    pub command: String,
    pub port: u32,
    pub url: String,
    pub log_path: String,
    pub is_running: bool,
}

/// Estado actual del entorno Linux embebido en el dispositivo.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LinuxStatus {
    pub is_rootfs_ready: bool,
    pub has_proot_binary: bool,
    pub is_64_bit: bool,
    pub rootfs_path: String,
    pub active_servers: Vec<LinuxBackgroundServer>,
}

/// Resultado de ejecutar un comando en la terminal Linux.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LinuxCommandResult {
    pub stdout: String,
    pub stderr: String,
    pub exit_code: i32,
    pub timed_out: bool,
    pub duration_ms: u32,
}

/// Estado de una sesión interactiva de terminal Linux (compartida entre usuario y AI).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TerminalSessionStatus {
    pub session_id: String,
    pub command: String,
    pub is_running: bool,
    pub waiting_for_input: bool,
    pub exit_code: Option<i32>,
    pub output_tail: String,
    pub duration_ms: u32,
}

/// Evento en tiempo real emitido por una sesión interactiva de terminal Linux hacia Flutter.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TerminalStreamEvent {
    pub session_id: String,
    pub chunk: String,
    pub is_stderr: bool,
    pub waiting_for_input: bool,
    pub is_finished: bool,
    pub exit_code: Option<i32>,
    pub duration_ms: u32,
}

/// Tipo de evento en tiempo real emitido por el agente AI durante streaming.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum AiStreamEventKind {
    Status,
    ReasoningDelta,
    TextDelta,
    ToolStarted,
    ToolFinished,
    FilesTouched,
    Completed,
    Error,
}

/// Evento en tiempo real del flujo AI (tokens de texto + herramientas en vivo + respuesta final).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiStreamEvent {
    pub kind: AiStreamEventKind,
    pub text: String,
    pub tool_name: Option<String>,
    pub tool_args_summary: Option<String>,
    pub tool_log: Option<AiToolCallLog>,
    pub touched_files: Vec<String>,
    pub final_response: Option<AiCodingResponse>,
}

/// Snapshot guardado de un proyecto para restauración instantánea ("Cápsula del Tiempo").
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SnapshotSummary {
    pub id: String,
    pub label: String,
    pub file_count: u32,
    pub created_at_ms: i64,
}
