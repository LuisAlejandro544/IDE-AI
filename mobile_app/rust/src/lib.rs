//! Módulo raíz de la librería Rust `rust_lib_ambercode`.
//! Conecta el gestor de proyectos web (`workspace`), el analizador de sintaxis (`analyzer`),
//! el servidor HTTP local de vista previa (`preview_server`), el agente AI (`ai_agent`)
//! y la fachada pública expuesta a Flutter (`api`).

pub mod ai_agent;
pub mod analyzer;
pub mod api;
mod frb_generated;
pub mod preview_server;
pub mod workspace;
