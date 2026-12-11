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

/// Resumen de un proyecto web para la pantalla principal.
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
}

/// Mensaje previo de conversación enviado como historial a la AI.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AiChatHistoryMessage {
    pub is_user: bool,
    pub content: String,
}

/// Petición enviada desde la pantalla AI Studio al motor Rust.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCodingRequest {
    pub provider: AiProviderKind,
    pub api_key: String,
    pub model: String,
    pub base_url: String,
    pub user_prompt: String,
    pub project_dir: String,
    pub active_file_path: String,
    pub chat_history: Vec<AiChatHistoryMessage>,
}

/// Archivo completo propuesto por el asistente AI.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ProposedFileChange {
    pub relative_path: String,
    pub content: String,
}

/// Respuesta estructurada del agente AI para mostrar en Flutter.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AiCodingResponse {
    pub explanation: String,
    pub proposed_files: Vec<ProposedFileChange>,
    pub raw_reply: String,
}
