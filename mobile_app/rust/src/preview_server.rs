//! Módulo `preview_server`: Servidor HTTP local asíncrono basado en Tokio.
//! Sirve los archivos del proyecto web activo en `127.0.0.1:<puerto>` para que el WebView
//! móvil ejecute HTML, CSS y JavaScript multi-archivo como un navegador real.
//! También inyecta un puente ligero en HTML para capturar `console.log`, `console.warn`
//! y `console.error` hacia la consola de AmberCode.

use anyhow::Result;
use once_cell::sync::OnceCell;
use std::path::{Path, PathBuf};
use std::sync::{Arc, RwLock};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::runtime::Runtime;

use crate::workspace::sanitize_relative_path;

static RUNTIME: OnceCell<Runtime> = OnceCell::new();
static CRYPTO_INIT: OnceCell<()> = OnceCell::new();
static ACTIVE_ROOT: OnceCell<Arc<RwLock<PathBuf>>> = OnceCell::new();
static SERVER_PORT: OnceCell<u16> = OnceCell::new();

const CONSOLE_BRIDGE_SCRIPT: &str = r#"<script>
(function() {
  if (window.__amberConsoleHooked) return;
  window.__amberConsoleHooked = true;
  function send(level, args) {
    try {
      var text = Array.prototype.slice.call(args).map(function(a) {
        if (typeof a === 'object') { try { return JSON.stringify(a); } catch(_) {} }
        return String(a);
      }).join(' ');
      if (window.AmberConsole && window.AmberConsole.postMessage) {
        window.AmberConsole.postMessage(JSON.stringify({ level: level, message: text }));
      }
    } catch (_) {}
  }
  ['log', 'warn', 'error', 'info'].forEach(function(lvl) {
    var orig = console[lvl];
    console[lvl] = function() {
      send(lvl, arguments);
      if (orig) orig.apply(console, arguments);
    };
  });
  window.addEventListener('error', function(e) {
    send('error', [e.message + ' (' + (e.filename || '') + ':' + (e.lineno || 0) + ')']);
  });
})();
</script>"#;

pub fn get_or_init_runtime() -> &'static Runtime {
    RUNTIME.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .build()
            .expect("No se pudo iniciar el runtime Tokio de AmberCode")
    })
}

/// Instala `ring` como proveedor criptográfico por defecto para `rustls`.
#[allow(deprecated)]
pub fn ensure_rustls_provider() {
    CRYPTO_INIT.get_or_init(|| {
        let _ = rustls::crypto::ring::default_provider().install_default();
    });
}

/// Construye un `reqwest::Client` usando las raíces X.509 embebidas de `webpki-root-certs`.
/// Evita `rustls-platform-verifier` en Android, que hace panic si no se inicializa vía JNI.
pub fn build_https_client(timeout_secs: u64) -> Result<reqwest::Client> {
    ensure_rustls_provider();
    let mut roots = Vec::with_capacity(webpki_root_certs::TLS_SERVER_ROOT_CERTS.len());
    for cert in webpki_root_certs::TLS_SERVER_ROOT_CERTS {
        roots.push(reqwest::Certificate::from_der(cert.as_ref())?);
    }
    let client = reqwest::Client::builder()
        .tls_certs_only(roots)
        .timeout(std::time::Duration::from_secs(timeout_secs))
        .build()?;
    Ok(client)
}

/// Inicia el servidor HTTP local una sola vez y devuelve la URL base `http://127.0.0.1:<puerto>`.
pub fn start_or_update_preview_server(project_dir: &Path) -> Result<String> {
    let root_store = ACTIVE_ROOT.get_or_init(|| Arc::new(RwLock::new(project_dir.to_path_buf())));
    {
        let mut guard = root_store.write().unwrap();
        *guard = project_dir.to_path_buf();
    }

    if let Some(port) = SERVER_PORT.get() {
        return Ok(format!("http://127.0.0.1:{}", port));
    }

    let rt = get_or_init_runtime();
    let root_clone = Arc::clone(root_store);

    let bound_port = rt.block_on(async move {
        let listener = TcpListener::bind("127.0.0.1:0").await?;
        let port = listener.local_addr()?.port();
        tokio::spawn(async move {
            loop {
                if let Ok((stream, _)) = listener.accept().await {
                    let root_ref = Arc::clone(&root_clone);
                    tokio::spawn(async move {
                        let _ = handle_connection(stream, root_ref).await;
                    });
                }
            }
        });
        Ok::<u16, anyhow::Error>(port)
    })?;

    let _ = SERVER_PORT.set(bound_port);
    Ok(format!("http://127.0.0.1:{}", bound_port))
}

async fn handle_connection(mut stream: TcpStream, root_ref: Arc<RwLock<PathBuf>>) -> Result<()> {
    let mut buf = [0u8; 8192];
    let n = stream.read(&mut buf).await?;
    if n == 0 {
        return Ok(());
    }
    let req_str = String::from_utf8_lossy(&buf[..n]);
    let raw_target = req_str
        .lines()
        .next()
        .and_then(|line| line.split_whitespace().nth(1))
        .unwrap_or("/");

    let path_only = raw_target.split('?').next().unwrap_or("/");
    let rel_str = if path_only == "/" {
        "index.html"
    } else {
        path_only.trim_start_matches('/')
    };

    let root_dir = root_ref.read().unwrap().clone();
    let target_file = match sanitize_relative_path(rel_str) {
        Ok(clean) => {
            let candidate = root_dir.join(&clean);
            if candidate.is_dir() {
                candidate.join("index.html")
            } else {
                candidate
            }
        }
        Err(_) => {
            write_http_response(&mut stream, "404 Not Found", "text/plain; charset=utf-8", b"Archivo no encontrado").await?;
            return Ok(());
        }
    };

    if !target_file.exists() {
        write_http_response(&mut stream, "404 Not Found", "text/plain; charset=utf-8", b"404 - No encontrado").await?;
        return Ok(());
    }

    let mime = mime_type_for_path(&target_file);
    let mut body = tokio::fs::read(&target_file).await?;

    if mime.starts_with("text/html") {
        let html = String::from_utf8_lossy(&body);
        body = inject_console_bridge(&html).into_bytes();
    }

    write_http_response(&mut stream, "200 OK", mime, &body).await?;
    Ok(())
}

async fn write_http_response(
    stream: &mut TcpStream,
    status: &str,
    content_type: &str,
    body: &[u8],
) -> Result<()> {
    let header = format!(
        "HTTP/1.1 {status}\r\nContent-Type: {content_type}\r\nContent-Length: {}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
        body.len()
    );
    stream.write_all(header.as_bytes()).await?;
    stream.write_all(body).await?;
    stream.flush().await?;
    Ok(())
}

/// Inyecta el script interceptor de consola antes de `</body>` si existe.
pub fn inject_console_bridge(html: &str) -> String {
    if let Some(idx) = html.rfind("</body>") {
        let mut out = String::with_capacity(html.len() + CONSOLE_BRIDGE_SCRIPT.len());
        out.push_str(&html[..idx]);
        out.push_str(CONSOLE_BRIDGE_SCRIPT);
        out.push_str(&html[idx..]);
        out
    } else {
        format!("{}\n{}", html, CONSOLE_BRIDGE_SCRIPT)
    }
}

pub fn mime_type_for_path(path: &Path) -> &'static str {
    match path.extension().and_then(|e| e.to_str()).unwrap_or("") {
        "html" | "htm" => "text/html; charset=utf-8",
        "css" => "text/css; charset=utf-8",
        "js" | "mjs" => "application/javascript; charset=utf-8",
        "json" => "application/json; charset=utf-8",
        "svg" => "image/svg+xml",
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "webp" => "image/webp",
        _ => "application/octet-stream",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn injects_bridge_before_closing_body() {
        let html = "<html><body><h1>Hi</h1></body></html>";
        let out = inject_console_bridge(html);
        assert!(out.contains("__amberConsoleHooked"));
        assert!(out.ends_with("</body></html>"));
    }

    #[test]
    fn builds_https_client_with_embedded_webpki_roots() {
        let client = build_https_client(30);
        assert!(client.is_ok());
    }
}
