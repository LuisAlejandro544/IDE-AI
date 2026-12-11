//! Módulo raíz de la librería Rust `rust_lib_ambercode`.
//! Conecta el gestor de proyectos (`workspace`), snapshots y edición por líneas (`snapshots`),
//! el analizador de sintaxis (`analyzer`), el servidor HTTP local de vista previa (`preview_server`),
//! el entorno Linux embebido PRoot + Alpine (`linux_env`), el escudo de seguridad (`security_shield`),
//! el agente AI con herramientas (`ai_agent`) y la fachada pública expuesta a Flutter (`api`).

pub mod ai_agent;
pub mod analyzer;
pub mod api;
mod frb_generated;
pub mod linux_env;
pub mod preview_server;
pub mod security_shield;
pub mod snapshots;
pub mod workspace;
