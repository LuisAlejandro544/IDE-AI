//! Módulo `ai_agent`: Cliente HTTP en Rust para asistentes de programación AI usando la API Key
//! propia del usuario (sin intermediarios ni costos ocultos).
//! Construye prompts con el contexto del proyecto web activo, consulta el endpoint configurado
//! (Gemini REST o cualquier API compatible con OpenAI Chat Completions) y extrae bloques
//! estructurados `<<<FILE: ruta>>> ... <<<END_FILE>>>` para aplicar cambios reales al proyecto.

use anyhow::{bail, Context, Result};
use once_cell::sync::OnceCell;
use std::path::Path;

pub use crate::api::models::{
    AiChatHistoryMessage, AiCodingRequest, AiCodingResponse, AiProviderKind, ProposedFileChange,
};
use crate::preview_server::get_or_init_runtime;
use crate::workspace::{load_project_context_files, write_file, ProjectFileContent};

static CRYPTO_INIT: OnceCell<()> = OnceCell::new();

// Se mantiene `ring` explícitamente porque compila de forma confiable con cargo-ndk en 32/64 bits
// sin requerir CMake/NASM adicionales que exige aws-lc-sys.
#[allow(deprecated)]
fn ensure_rustls_provider() {
    CRYPTO_INIT.get_or_init(|| {
        let _ = rustls::crypto::ring::default_provider().install_default();
    });
}

const SYSTEM_INSTRUCTION: &str = r#"Eres un ingeniero web senior integrado en AmberCode IDE (un entorno móvil).
El usuario está programando aplicaciones web (HTML, CSS, JavaScript, JSON, SVG).
Cuando generes o modifiques código, responde en español claro y entrega cada archivo completo dentro de bloques con este formato exacto:

<<<FILE: ruta/del/archivo.ext>>>
(código completo del archivo sin markdown ```)
<<<END_FILE>>>

Reglas importantes:
1. Siempre entrega el contenido completo de cada archivo modificado (no uses "...resto del código...").
2. Mantén los archivos limpios, responsivos para pantallas móviles y sin errores de sintaxis.
3. Si el usuario pide un diseño, evita colores apagados, azules o morados genéricos salvo que el usuario los pida explícitamente."#;

/// Normaliza el historial previo respetando límites de mensajes/caracteres y fusionando
/// turnos consecutivos del mismo rol para mantener alternancia válida en las APIs AI.
pub fn normalize_chat_history(
    history: &[AiChatHistoryMessage],
    max_messages: usize,
    max_chars: usize,
) -> Vec<AiChatHistoryMessage> {
    let mut selected_rev = Vec::new();
    let mut used_chars = 0usize;

    for msg in history.iter().rev() {
        let trimmed = msg.content.trim();
        if trimmed.is_empty() {
            continue;
        }
        let msg_chars = trimmed.chars().count();
        if selected_rev.len() >= max_messages {
            break;
        }
        if !selected_rev.is_empty() && used_chars + msg_chars > max_chars {
            break;
        }
        used_chars += msg_chars;
        selected_rev.push(AiChatHistoryMessage {
            is_user: msg.is_user,
            content: trimmed.to_string(),
        });
    }

    selected_rev.reverse();

    let mut merged: Vec<AiChatHistoryMessage> = Vec::new();
    for msg in selected_rev {
        if let Some(last) = merged.last_mut() {
            if last.is_user == msg.is_user {
                last.content.push_str("\n\n");
                last.content.push_str(&msg.content);
                continue;
            }
        }
        merged.push(msg);
    }

    merged
}

/// Construye el arreglo `contents` de Gemini alternando `user`/`model` y dejando el prompt actual al final.
pub fn build_gemini_contents(
    history: &[AiChatHistoryMessage],
    current_prompt: &str,
) -> Vec<serde_json::Value> {
    let mut normalized = normalize_chat_history(history, 16, 14_000);

    // Gemini requiere que la conversación comience con turno `user`.
    while normalized.first().is_some_and(|m| !m.is_user) {
        normalized.remove(0);
    }

    // Si el historial termina en `user`, se fusiona con el prompt actual para evitar dos `user` seguidos.
    let mut final_user_prompt = current_prompt.to_string();
    if normalized.last().is_some_and(|m| m.is_user) {
        if let Some(trailing_user) = normalized.pop() {
            final_user_prompt = format!(
                "{}\n\n{}",
                trailing_user.content,
                current_prompt.trim_start()
            );
        }
    }

    let mut contents: Vec<serde_json::Value> = normalized
        .into_iter()
        .map(|msg| {
            serde_json::json!({
                "role": if msg.is_user { "user" } else { "model" },
                "parts": [{ "text": msg.content }]
            })
        })
        .collect();

    contents.push(serde_json::json!({
        "role": "user",
        "parts": [{ "text": final_user_prompt }]
    }));

    contents
}

/// Construye el arreglo `messages` estilo OpenAI Chat Completions con historial previo.
pub fn build_openai_messages(
    history: &[AiChatHistoryMessage],
    current_prompt: &str,
) -> Vec<serde_json::Value> {
    let normalized = normalize_chat_history(history, 16, 14_000);
    let mut messages = vec![serde_json::json!({
        "role": "system",
        "content": SYSTEM_INSTRUCTION
    })];

    for msg in normalized {
        messages.push(serde_json::json!({
            "role": if msg.is_user { "user" } else { "assistant" },
            "content": msg.content
        }));
    }

    messages.push(serde_json::json!({
        "role": "user",
        "content": current_prompt
    }));

    messages
}

/// Construye el mensaje completo con el código actual del proyecto para dar contexto preciso a la AI.
pub fn build_context_prompt(
    user_prompt: &str,
    active_file_path: &str,
    files: &[ProjectFileContent],
) -> String {
    let mut out = String::new();
    if !active_file_path.is_empty() {
        out.push_str(&format!("Archivo abierto actualmente: {}\n\n", active_file_path));
    }
    if !files.is_empty() {
        out.push_str("Archivos actuales del proyecto:\n");
        for f in files {
            out.push_str(&format!(
                "--- {} ---\n{}\n\n",
                f.relative_path, f.content
            ));
        }
    }
    out.push_str("Solicitud del usuario:\n");
    out.push_str(user_prompt.trim());
    out
}

/// Extrae los bloques `<<<FILE: ...>>> ... <<<END_FILE>>>` y deja el texto restante como explicación.
pub fn parse_ai_file_blocks(raw: &str) -> (String, Vec<ProposedFileChange>) {
    let mut files = Vec::new();
    let mut explanation = String::new();
    let mut cursor = 0usize;

    while let Some(start_rel) = raw[cursor..].find("<<<FILE:") {
        let block_start = cursor + start_rel;
        explanation.push_str(&raw[cursor..block_start]);

        let after_marker = block_start + "<<<FILE:".len();
        let Some(header_end_rel) = raw[after_marker..].find(">>>") else {
            break;
        };
        let path_part = raw[after_marker..after_marker + header_end_rel].trim();
        let content_start = after_marker + header_end_rel + ">>>".len();

        let Some(end_rel) = raw[content_start..].find("<<<END_FILE>>>") else {
            break;
        };
        let raw_content = &raw[content_start..content_start + end_rel];
        let trimmed_content = raw_content
            .trim_start_matches(['\r', '\n'])
            .trim_end_matches(['\r', '\n']);

        if !path_part.is_empty() {
            files.push(ProposedFileChange {
                relative_path: path_part.to_string(),
                content: format!("{}\n", trimmed_content),
            });
        }

        cursor = content_start + end_rel + "<<<END_FILE>>>".len();
    }

    if cursor < raw.len() {
        explanation.push_str(&raw[cursor..]);
    }

    let clean_explanation = explanation.trim().to_string();
    (clean_explanation, files)
}

/// Ejecuta la llamada HTTP a la API AI usando el runtime Tokio de Rust y la clave del usuario.
pub fn execute_ai_request(req: AiCodingRequest) -> Result<AiCodingResponse> {
    if req.api_key.trim().is_empty() {
        bail!("Debes configurar tu API Key personal en Ajustes antes de usar el asistente AI.");
    }
    if req.user_prompt.trim().is_empty() {
        bail!("Escribe una instrucción para la AI.");
    }

    ensure_rustls_provider();

    let project_path = Path::new(&req.project_dir);
    let context_files = if project_path.exists() {
        load_project_context_files(project_path, 40_000).unwrap_or_default()
    } else {
        Vec::new()
    };
    let full_prompt = build_context_prompt(&req.user_prompt, &req.active_file_path, &context_files);

    let rt = get_or_init_runtime();
    let raw_reply = rt.block_on(async move {
        let client = reqwest::Client::builder()
            .timeout(std::time::Duration::from_secs(90))
            .build()?;

        match req.provider {
            AiProviderKind::GeminiRest => {
                let model = if req.model.trim().is_empty() {
                    "gemini-2.5-flash"
                } else {
                    req.model.trim()
                };
                let base = if req.base_url.trim().is_empty() {
                    "https://generativelanguage.googleapis.com"
                } else {
                    req.base_url.trim().trim_end_matches('/')
                };
                let url = format!("{}/v1beta/models/{}:generateContent", base, model);

                let contents = build_gemini_contents(&req.chat_history, &full_prompt);
                let payload = serde_json::json!({
                    "systemInstruction": {
                        "parts": [{ "text": SYSTEM_INSTRUCTION }]
                    },
                    "contents": contents,
                    "generationConfig": {
                        "temperature": 0.35
                    }
                });

                let resp = client
                    .post(&url)
                    .header("x-goog-api-key", req.api_key.trim())
                    .json(&payload)
                    .send()
                    .await
                    .context("Error de red al conectar con el servidor AI")?;

                let status = resp.status();
                let body_text = resp.text().await?;
                if !status.is_success() {
                    bail!("Error de la API ({}): {}", status.as_u16(), body_text);
                }

                let json: serde_json::Value = serde_json::from_str(&body_text)?;
                let text = json["candidates"][0]["content"]["parts"][0]["text"]
                    .as_str()
                    .unwrap_or("")
                    .to_string();
                if text.is_empty() {
                    bail!("La API no devolvió contenido legible.");
                }
                Ok::<String, anyhow::Error>(text)
            }
            AiProviderKind::OpenAiCompatible => {
                let model = if req.model.trim().is_empty() {
                    "gpt-4o-mini"
                } else {
                    req.model.trim()
                };
                let base = if req.base_url.trim().is_empty() {
                    "https://api.openai.com/v1"
                } else {
                    req.base_url.trim().trim_end_matches('/')
                };
                let url = format!("{}/chat/completions", base);

                let messages = build_openai_messages(&req.chat_history, &full_prompt);
                let payload = serde_json::json!({
                    "model": model,
                    "temperature": 0.35,
                    "messages": messages
                });

                let resp = client
                    .post(&url)
                    .bearer_auth(req.api_key.trim())
                    .json(&payload)
                    .send()
                    .await
                    .context("Error de red al conectar con el endpoint compatible")?;

                let status = resp.status();
                let body_text = resp.text().await?;
                if !status.is_success() {
                    bail!("Error de la API ({}): {}", status.as_u16(), body_text);
                }

                let json: serde_json::Value = serde_json::from_str(&body_text)?;
                let text = json["choices"][0]["message"]["content"]
                    .as_str()
                    .unwrap_or("")
                    .to_string();
                if text.is_empty() {
                    bail!("El proveedor AI devolvió una respuesta vacía.");
                }
                Ok::<String, anyhow::Error>(text)
            }
        }
    })?;

    let (explanation, proposed_files) = parse_ai_file_blocks(&raw_reply);
    let final_explanation = if explanation.is_empty() && !proposed_files.is_empty() {
        format!("Se generaron {} archivo(s) listos para aplicar.", proposed_files.len())
    } else {
        explanation
    };

    Ok(AiCodingResponse {
        explanation: final_explanation,
        proposed_files,
        raw_reply,
    })
}

/// Escribe todos los archivos propuestos por la AI dentro del proyecto indicado.
pub fn apply_proposed_changes(
    project_dir: &str,
    changes: &[ProposedFileChange],
) -> Result<u32> {
    let dir = Path::new(project_dir);
    let mut count = 0u32;
    for item in changes {
        write_file(dir, &item.relative_path, &item.content)?;
        count += 1;
    }
    Ok(count)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_multiple_file_blocks_cleanly() {
        let reply = r#"He actualizado la interfaz web.

<<<FILE: index.html>>>
<!DOCTYPE html>
<html><body><h1>Hola</h1></body></html>
<<<END_FILE>>>

<<<FILE: styles.css>>>
body { background: #121614; }
<<<END_FILE>>>

Listo para probar."#;

        let (explanation, files) = parse_ai_file_blocks(reply);
        assert_eq!(files.len(), 2);
        assert_eq!(files[0].relative_path, "index.html");
        assert!(files[0].content.contains("<h1>Hola</h1>"));
        assert_eq!(files[1].relative_path, "styles.css");
        assert!(explanation.contains("He actualizado la interfaz web."));
        assert!(explanation.contains("Listo para probar."));
    }

    #[test]
    fn builds_gemini_contents_with_valid_role_alternation() {
        let history = vec![
            AiChatHistoryMessage {
                is_user: false,
                content: "Mensaje huérfano inicial".to_string(),
            },
            AiChatHistoryMessage {
                is_user: true,
                content: "Crea un botón".to_string(),
            },
            AiChatHistoryMessage {
                is_user: false,
                content: "Botón creado.".to_string(),
            },
            AiChatHistoryMessage {
                is_user: true,
                content: "Intento previo sin respuesta".to_string(),
            },
        ];

        let contents = build_gemini_contents(&history, "Hazlo verde esmeralda");
        assert_eq!(contents.len(), 3);
        assert_eq!(contents[0]["role"], "user");
        assert_eq!(contents[1]["role"], "model");
        assert_eq!(contents[2]["role"], "user");
        let last_text = contents[2]["parts"][0]["text"].as_str().unwrap();
        assert!(last_text.contains("Intento previo sin respuesta"));
        assert!(last_text.contains("Hazlo verde esmeralda"));
    }

    #[test]
    fn builds_openai_messages_including_system_and_history() {
        let history = vec![
            AiChatHistoryMessage {
                is_user: true,
                content: "Hola".to_string(),
            },
            AiChatHistoryMessage {
                is_user: false,
                content: "¿Qué deseas construir?".to_string(),
            },
        ];

        let messages = build_openai_messages(&history, "Una calculadora");
        assert_eq!(messages.len(), 4);
        assert_eq!(messages[0]["role"], "system");
        assert_eq!(messages[1]["role"], "user");
        assert_eq!(messages[2]["role"], "assistant");
        assert_eq!(messages[3]["role"], "user");
        assert_eq!(messages[3]["content"], "Una calculadora");
    }
}
