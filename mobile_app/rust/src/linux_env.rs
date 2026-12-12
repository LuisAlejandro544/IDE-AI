//! Módulo `linux_env`: Motor nativo del entorno Linux real (PRoot + Alpine Linux) en Rust.
//! Su lógica gestiona:
//! 1. Descompresión segura de `alpine-minirootfs` en el almacenamiento privado de la app (`filesDir`)
//!    usando `flate2` + `tar`, configurando DNS (`/etc/resolv.conf`) y repositorios `apk`.
//! 2. Ejecución de comandos Linux reales vía `libproot.so` (`nativeLibraryDir`) con montaje directo
//!    del proyecto activo en `/workspace`, cumpliendo con las políticas W^X de Android 10+.
//! 3. Sesiones de terminal interactivas bidireccionales (stdin/stdout/stderr en vivo) compartidas
//!    entre el usuario y la AI para responder prompts como `y/n`, contraseñas o REPLs.
//! 4. Gestión de servidores dev en segundo plano (`node`, `python`, `vite`, etc.) con logs y puertos
//!    para conectarlos directamente al WebView de Vista Previa.

use anyhow::{bail, Context, Result};
use flate2::read::GzDecoder;
use once_cell::sync::OnceCell;
use std::collections::HashMap;
use std::fs;
use std::io::{Read, Write};
use std::path::{Component, Path, PathBuf};
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::{Arc, Mutex, RwLock};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use tar::{Archive, EntryType};

pub use crate::api::models::{
    LinuxBackgroundServer, LinuxCommandResult, LinuxStatus, TerminalSessionStatus,
    TerminalStreamEvent,
};

const MAX_OUTPUT_BYTES: usize = 64 * 1024;
const ROOTFS_DIR_NAME: &str = "linux_rootfs";
const PROOT_TMP_NAME: &str = "proot_tmp";
const ROOTFS_READY_MARKER: &str = ".ambercode_rootfs_ready";

#[derive(Debug, Clone)]
pub struct LinuxRuntimeConfig {
    pub native_lib_dir: PathBuf,
    pub files_dir: PathBuf,
    pub is_64_bit: bool,
}

struct ActiveBgServer {
    meta: LinuxBackgroundServer,
    child: Child,
}

struct InteractiveSessionState {
    session_id: String,
    command: String,
    started: Instant,
    is_running: bool,
    waiting_for_input: bool,
    exit_code: Option<i32>,
    output: String,
    last_output_at: Instant,
    event_sink: Option<Arc<dyn Fn(TerminalStreamEvent) + Send + Sync>>,
}

pub struct InteractiveTerminalSession {
    state: Mutex<InteractiveSessionState>,
    stdin: Mutex<Option<ChildStdin>>,
    child: Mutex<Child>,
}

#[derive(Debug, Clone)]
pub enum AiTerminalStepOutcome {
    Finished {
        exit_code: i32,
        output: String,
        duration_ms: u32,
    },
    WaitingForInput {
        session_id: String,
        output: String,
        duration_ms: u32,
    },
    TimedOut {
        output: String,
        duration_ms: u32,
    },
}

static RUNTIME_CFG: OnceCell<RwLock<Option<LinuxRuntimeConfig>>> = OnceCell::new();
static BG_SERVERS: OnceCell<Mutex<Vec<ActiveBgServer>>> = OnceCell::new();
static TERMINAL_SESSIONS: OnceCell<Mutex<HashMap<String, Arc<InteractiveTerminalSession>>>> =
    OnceCell::new();

fn cfg_lock() -> &'static RwLock<Option<LinuxRuntimeConfig>> {
    RUNTIME_CFG.get_or_init(|| RwLock::new(None))
}

fn bg_servers_lock() -> &'static Mutex<Vec<ActiveBgServer>> {
    BG_SERVERS.get_or_init(|| Mutex::new(Vec::new()))
}

fn terminal_sessions_lock() -> &'static Mutex<HashMap<String, Arc<InteractiveTerminalSession>>> {
    TERMINAL_SESSIONS.get_or_init(|| Mutex::new(HashMap::new()))
}

fn now_ms() -> u128 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0)
}

/// Registra las rutas del sistema Android proporcionadas por `MainActivity` al iniciar la app.
pub fn configure_linux_runtime(native_lib_dir: String, files_dir: String, is_64_bit: bool) {
    let cfg = LinuxRuntimeConfig {
        native_lib_dir: PathBuf::from(native_lib_dir),
        files_dir: PathBuf::from(files_dir),
        is_64_bit,
    };
    if let Ok(mut guard) = cfg_lock().write() {
        *guard = Some(cfg);
    }
}

pub fn get_linux_runtime_config() -> Option<LinuxRuntimeConfig> {
    cfg_lock().read().ok().and_then(|g| g.clone())
}

pub fn rootfs_dir_for(files_dir: &Path) -> PathBuf {
    files_dir.join(ROOTFS_DIR_NAME)
}

pub fn proot_tmp_dir_for(files_dir: &Path) -> PathBuf {
    files_dir.join(PROOT_TMP_NAME)
}

pub fn has_proot_binaries(native_lib_dir: &Path) -> bool {
    native_lib_dir.join("libproot.so").exists()
        && native_lib_dir.join("libproot_loader.so").exists()
        && native_lib_dir.join("libtalloc.so").exists()
        && native_lib_dir.join("libandroid-shmem.so").exists()
}

pub fn is_rootfs_ready(files_dir: &Path) -> bool {
    let rootfs = rootfs_dir_for(files_dir);
    rootfs.join(ROOTFS_READY_MARKER).exists()
        && (rootfs.join("bin/sh").exists() || rootfs.join("bin/busybox").exists())
}

/// Devuelve el estado actual del subsistema Linux y los servidores activos en segundo plano.
pub fn get_linux_status() -> LinuxStatus {
    let active_servers = list_linux_background_servers();
    match get_linux_runtime_config() {
        Some(cfg) => LinuxStatus {
            is_rootfs_ready: is_rootfs_ready(&cfg.files_dir),
            has_proot_binary: has_proot_binaries(&cfg.native_lib_dir),
            is_64_bit: cfg.is_64_bit,
            rootfs_path: rootfs_dir_for(&cfg.files_dir).to_string_lossy().to_string(),
            active_servers,
        },
        None => LinuxStatus {
            is_rootfs_ready: false,
            has_proot_binary: false,
            is_64_bit: true,
            rootfs_path: String::new(),
            active_servers,
        },
    }
}

fn sanitize_tar_entry_path(raw_path: &Path) -> Option<PathBuf> {
    let mut clean = PathBuf::new();
    for comp in raw_path.components() {
        match comp {
            Component::Normal(part) => clean.push(part),
            Component::CurDir => {}
            Component::ParentDir | Component::RootDir | Component::Prefix(_) => return None,
        }
    }
    if clean.as_os_str().is_empty() {
        None
    } else {
        Some(clean)
    }
}

/// Extrae un tarball `alpine-minirootfs-*.tar.gz` en `<files_dir>/linux_rootfs` y configura DNS/APK.
pub fn install_alpine_rootfs_from_tarball(files_dir: &Path, tarball_path: &Path) -> Result<()> {
    if !tarball_path.exists() {
        bail!(
            "No se encontró la imagen Alpine minirootfs en {}",
            tarball_path.display()
        );
    }

    let rootfs = rootfs_dir_for(files_dir);
    if is_rootfs_ready(files_dir) {
        return Ok(());
    }

    if rootfs.exists() {
        let _ = fs::remove_dir_all(&rootfs);
    }
    fs::create_dir_all(&rootfs)?;
    fs::create_dir_all(proot_tmp_dir_for(files_dir))?;

    let tar_gz = fs::File::open(tarball_path)
        .with_context(|| format!("No se pudo abrir {}", tarball_path.display()))?;
    let decoder = GzDecoder::new(tar_gz);
    let mut archive = Archive::new(decoder);

    let mut deferred_links: Vec<(PathBuf, PathBuf, EntryType)> = Vec::new();

    for entry_res in archive.entries()? {
        let mut entry = entry_res?;
        let entry_type = entry.header().entry_type();
        let raw_path = entry.path()?.into_owned();
        let Some(rel_path) = sanitize_tar_entry_path(&raw_path) else {
            continue;
        };
        let target = rootfs.join(&rel_path);

        match entry_type {
            EntryType::Directory => {
                fs::create_dir_all(&target)?;
                #[cfg(unix)]
                if let Ok(mode) = entry.header().mode() {
                    use std::os::unix::fs::PermissionsExt;
                    let _ = fs::set_permissions(&target, fs::Permissions::from_mode(mode | 0o700));
                }
            }
            EntryType::Regular | EntryType::Continuous => {
                if let Some(parent) = target.parent() {
                    fs::create_dir_all(parent)?;
                }
                let mut out_file = fs::File::create(&target)?;
                std::io::copy(&mut entry, &mut out_file)?;
                #[cfg(unix)]
                if let Ok(mode) = entry.header().mode() {
                    use std::os::unix::fs::PermissionsExt;
                    let _ = fs::set_permissions(&target, fs::Permissions::from_mode(mode | 0o600));
                }
            }
            EntryType::Symlink | EntryType::Link => {
                if let Some(link_name) = entry.link_name()? {
                    deferred_links.push((target, link_name.into_owned(), entry_type));
                }
            }
            _ => {}
        }
    }

    // Crea symlinks y hardlinks después de extraer archivos regulares.
    for (target, link_dest, kind) in deferred_links {
        if let Some(parent) = target.parent() {
            let _ = fs::create_dir_all(parent);
        }
        if target.exists() || target.symlink_metadata().is_ok() {
            let _ = fs::remove_file(&target);
        }
        match kind {
            EntryType::Symlink => {
                #[cfg(unix)]
                {
                    let _ = std::os::unix::fs::symlink(&link_dest, &target);
                }
            }
            EntryType::Link => {
                if let Some(clean_link) = sanitize_tar_entry_path(&link_dest) {
                    let src = rootfs.join(clean_link);
                    if fs::hard_link(&src, &target).is_err() && src.exists() {
                        let _ = fs::copy(&src, &target);
                    }
                }
            }
            _ => {}
        }
    }

    // Configura carpetas base, DNS y repositorios Alpine para `apk add`.
    for dir in ["etc", "etc/apk", "root", "tmp", "workspace", "dev", "proc", "sys"] {
        let _ = fs::create_dir_all(rootfs.join(dir));
    }
    fs::write(
        rootfs.join("etc/resolv.conf"),
        "nameserver 1.1.1.1\nnameserver 8.8.8.8\n",
    )?;
    let repos_path = rootfs.join("etc/apk/repositories");
    if !repos_path.exists() {
        fs::write(
            &repos_path,
            "https://dl-cdn.alpinelinux.org/alpine/latest-stable/main\nhttps://dl-cdn.alpinelinux.org/alpine/latest-stable/community\n",
        )?;
    }
    fs::write(
        rootfs.join("root/.profile"),
        "export HOME=/root\nexport PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\ncd /workspace 2>/dev/null || true\n",
    )?;
    fs::write(rootfs.join(ROOTFS_READY_MARKER), "ok\n")?;

    Ok(())
}

/// Construye los argumentos estándar de PRoot montando el proyecto en `/workspace`.
pub fn build_proot_args(rootfs_dir: &Path, project_dir: &Path, command: &str) -> Vec<String> {
    vec![
        "--link2symlink".to_string(),
        "-0".to_string(),
        "-r".to_string(),
        rootfs_dir.to_string_lossy().to_string(),
        "-w".to_string(),
        "/workspace".to_string(),
        "-b".to_string(),
        "/dev".to_string(),
        "-b".to_string(),
        "/proc".to_string(),
        "-b".to_string(),
        "/sys".to_string(),
        "-b".to_string(),
        format!("{}:/workspace", project_dir.to_string_lossy()),
        "/bin/sh".to_string(),
        "-lc".to_string(),
        command.to_string(),
    ]
}

fn prepare_proot_command(
    cfg: &LinuxRuntimeConfig,
    project_dir: &Path,
    shell_command: &str,
) -> Result<Command> {
    if !has_proot_binaries(&cfg.native_lib_dir) {
        bail!(
            "No se encontraron los binarios nativos de PRoot en {}. Compila el APK con setup_linux_env.sh.",
            cfg.native_lib_dir.display()
        );
    }
    if !is_rootfs_ready(&cfg.files_dir) {
        bail!("El entorno Alpine Linux aún no está inicializado. Ábrelo o inicialízalo primero.");
    }
    if !project_dir.exists() {
        bail!("La carpeta del proyecto no existe: {}", project_dir.display());
    }

    let tmp_dir = proot_tmp_dir_for(&cfg.files_dir);
    let _ = fs::create_dir_all(&tmp_dir);

    let proot_bin = cfg.native_lib_dir.join("libproot.so");
    let loader_bin = cfg.native_lib_dir.join("libproot_loader.so");
    let loader32_bin = cfg.native_lib_dir.join("libproot_loader32.so");

    let mut cmd = Command::new(&proot_bin);
    cmd.args(build_proot_args(
        &rootfs_dir_for(&cfg.files_dir),
        project_dir,
        shell_command,
    ));

    cmd.env("LD_LIBRARY_PATH", &cfg.native_lib_dir);
    cmd.env("PROOT_LOADER", &loader_bin);
    if loader32_bin.exists() {
        cmd.env("PROOT_LOADER_32", &loader32_bin);
    }
    cmd.env("PROOT_TMP_DIR", &tmp_dir);
    cmd.env("HOME", "/root");
    cmd.env("TERM", "xterm-256color");
    cmd.env("LANG", "C.UTF-8");
    cmd.env("PYTHONUNBUFFERED", "1");
    cmd.env(
        "PATH",
        "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
    );
    cmd.env_remove("LD_PRELOAD");
    Ok(cmd)
}

fn append_capped_output(buf: &mut String, chunk: &str) {
    buf.push_str(chunk);
    if buf.len() > MAX_OUTPUT_BYTES {
        let mut cut = buf.len() - MAX_OUTPUT_BYTES;
        while cut < buf.len() && !buf.is_char_boundary(cut) {
            cut += 1;
        }
        *buf = format!("... [inicio recortado] ...\n{}", &buf[cut..]);
    }
}

fn tail_output(output: &str, max_chars: usize) -> String {
    let count = output.chars().count();
    if count <= max_chars {
        output.to_string()
    } else {
        output
            .chars()
            .skip(count - max_chars)
            .collect::<String>()
    }
}

/// Detecta heurísticamente si la salida reciente de un proceso espera respuesta interactiva (`y/n`, prompt, contraseña, REPL).
pub fn looks_like_interactive_prompt(output: &str) -> bool {
    let tail: String = output
        .chars()
        .rev()
        .take(220)
        .collect::<Vec<_>>()
        .into_iter()
        .rev()
        .collect();
    let trimmed_end = tail.trim_end_matches(' ');
    let last_line = tail.lines().last().unwrap_or(&tail);
    let lower = last_line.to_ascii_lowercase();

    if lower.contains("[y/n]")
        || lower.contains("(y/n)")
        || lower.contains("[yes/no]")
        || lower.contains("(yes/no)")
        || lower.contains("(s/n)")
        || lower.contains("[s/n]")
        || lower.contains("continue?")
        || lower.contains("proceed?")
        || lower.contains("overwrite?")
        || lower.contains("confirm")
        || lower.contains("password")
        || lower.contains("passphrase")
        || lower.contains("press enter")
        || lower.contains("presiona enter")
        || lower.contains("ok to proceed")
        || lower.contains("is this ok")
    {
        return true;
    }

    // Si no termina con salto de línea y termina en `?`, `:`, `>`, `$`, `#` o `>>>`
    if !tail.ends_with('\n') && !trimmed_end.is_empty() {
        if trimmed_end.ends_with('?')
            || trimmed_end.ends_with(':')
            || trimmed_end.ends_with(">>>")
            || trimmed_end.ends_with("...")
            || trimmed_end.ends_with('$')
            || trimmed_end.ends_with('#')
            || trimmed_end.ends_with('>')
        {
            return true;
        }
    }

    false
}

fn spawn_stream_reader<R: Read + Send + 'static>(
    mut reader: R,
    session: Arc<InteractiveTerminalSession>,
    is_stderr: bool,
) -> std::thread::JoinHandle<()> {
    std::thread::spawn(move || {
        let mut buf = [0u8; 1024];
        while let Ok(n) = reader.read(&mut buf) {
            if n == 0 {
                break;
            }
            let text = String::from_utf8_lossy(&buf[..n]).to_string();
            let event = {
                let Ok(mut st) = session.state.lock() else {
                    break;
                };
                append_capped_output(&mut st.output, &text);
                st.last_output_at = Instant::now();
                st.waiting_for_input = false;
                let duration_ms = st.started.elapsed().as_millis().min(u32::MAX as u128) as u32;
                st.event_sink.as_ref().map(|sink| {
                    (
                        Arc::clone(sink),
                        TerminalStreamEvent {
                            session_id: st.session_id.clone(),
                            chunk: text,
                            is_stderr,
                            waiting_for_input: false,
                            is_finished: false,
                            exit_code: None,
                            duration_ms,
                        },
                    )
                })
            };
            if let Some((sink, ev)) = event {
                sink(ev);
            }
        }
    })
}

fn spawn_interactive_session_from_command(
    mut cmd: Command,
    command_label: &str,
    sink: Option<Arc<dyn Fn(TerminalStreamEvent) + Send + Sync>>,
) -> Result<Arc<InteractiveTerminalSession>> {
    cmd.stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());

    let mut child = cmd
        .spawn()
        .context("Error al iniciar el proceso interactivo en Linux")?;

    let stdin = child.stdin.take();
    let stdout = child.stdout.take();
    let stderr = child.stderr.take();

    let session_id = format!("term_{}", now_ms());
    let session = Arc::new(InteractiveTerminalSession {
        state: Mutex::new(InteractiveSessionState {
            session_id: session_id.clone(),
            command: command_label.to_string(),
            started: Instant::now(),
            is_running: true,
            waiting_for_input: false,
            exit_code: None,
            output: String::new(),
            last_output_at: Instant::now(),
            event_sink: sink.clone(),
        }),
        stdin: Mutex::new(stdin),
        child: Mutex::new(child),
    });

    if let Ok(mut map) = terminal_sessions_lock().lock() {
        // Limpia sesiones finalizadas antiguas para mantener la memoria acotada.
        map.retain(|_, s| s.state.lock().map(|st| st.is_running).unwrap_or(false));
        map.insert(session_id.clone(), Arc::clone(&session));
    }

    if let Some(cb) = &sink {
        cb(TerminalStreamEvent {
            session_id: session_id.clone(),
            chunk: String::new(),
            is_stderr: false,
            waiting_for_input: false,
            is_finished: false,
            exit_code: None,
            duration_ms: 0,
        });
    }

    let out_handle = stdout.map(|r| spawn_stream_reader(r, Arc::clone(&session), false));
    let err_handle = stderr.map(|r| spawn_stream_reader(r, Arc::clone(&session), true));

    let mon_session = Arc::clone(&session);
    std::thread::spawn(move || {
        let mut exit_code_val = -1;
        loop {
            let status_res = {
                let Ok(mut ch) = mon_session.child.lock() else {
                    break;
                };
                ch.try_wait()
            };

            match status_res {
                Ok(Some(status)) => {
                    exit_code_val = status.code().unwrap_or(-1);
                    break;
                }
                Ok(None) => {
                    let prompt_event = {
                        if let Ok(mut st) = mon_session.state.lock() {
                            let idle = st.last_output_at.elapsed();
                            let prompt_hit = !st.waiting_for_input
                                && ((idle >= Duration::from_millis(350)
                                    && looks_like_interactive_prompt(&st.output))
                                    || (idle >= Duration::from_millis(2800)
                                        && !st.output.is_empty()));
                            if prompt_hit {
                                st.waiting_for_input = true;
                                let duration_ms =
                                    st.started.elapsed().as_millis().min(u32::MAX as u128) as u32;
                                st.event_sink.as_ref().map(|s| {
                                    (
                                        Arc::clone(s),
                                        TerminalStreamEvent {
                                            session_id: st.session_id.clone(),
                                            chunk: String::new(),
                                            is_stderr: false,
                                            waiting_for_input: true,
                                            is_finished: false,
                                            exit_code: None,
                                            duration_ms,
                                        },
                                    )
                                })
                            } else {
                                None
                            }
                        } else {
                            None
                        }
                    };
                    if let Some((s, ev)) = prompt_event {
                        s(ev);
                    }
                    std::thread::sleep(Duration::from_millis(50));
                }
                Err(_) => break,
            }
        }

        if let Some(h) = out_handle {
            let _ = h.join();
        }
        if let Some(h) = err_handle {
            let _ = h.join();
        }
        if let Ok(mut sin) = mon_session.stdin.lock() {
            *sin = None;
        }

        let finish_event = {
            if let Ok(mut st) = mon_session.state.lock() {
                st.is_running = false;
                st.waiting_for_input = false;
                st.exit_code = Some(exit_code_val);
                let duration_ms = st.started.elapsed().as_millis().min(u32::MAX as u128) as u32;
                let sink_opt = st.event_sink.take();
                sink_opt.map(|s| {
                    (
                        s,
                        TerminalStreamEvent {
                            session_id: st.session_id.clone(),
                            chunk: String::new(),
                            is_stderr: false,
                            waiting_for_input: false,
                            is_finished: true,
                            exit_code: Some(exit_code_val),
                            duration_ms,
                        },
                    )
                })
            } else {
                None
            }
        };

        if let Some((s, ev)) = finish_event {
            s(ev);
        }
    });

    Ok(session)
}

/// Inicia una sesión interactiva en Alpine Linux (PRoot) enviando eventos en tiempo real.
pub fn start_interactive_terminal_session<F>(
    project_dir: &Path,
    command: &str,
    on_event: F,
) -> Result<String>
where
    F: Fn(TerminalStreamEvent) + Send + Sync + 'static,
{
    let trimmed = command.trim();
    if trimmed.is_empty() {
        bail!("El comando de terminal no puede estar vacío.");
    }
    let cfg = get_linux_runtime_config()
        .context("El runtime Android de Linux aún no ha sido inicializado.")?;
    let cmd = prepare_proot_command(&cfg, project_dir, trimmed)?;
    let session = spawn_interactive_session_from_command(cmd, trimmed, Some(Arc::new(on_event)))?;
    let id = session
        .state
        .lock()
        .map(|s| s.session_id.clone())
        .unwrap_or_default();
    Ok(id)
}

/// Envía entrada estándar (`y`, `n`, texto, `CTRL+C`, `CTRL+D`) a una sesión interactiva activa.
pub fn send_terminal_session_input(
    session_id: &str,
    input: &str,
    append_newline: bool,
    wait_ms: u64,
) -> Result<TerminalSessionStatus> {
    let session = {
        let map = terminal_sessions_lock()
            .lock()
            .map_err(|_| anyhow::anyhow!("No se pudo acceder a las sesiones de terminal"))?;
        map.get(session_id)
            .cloned()
            .with_context(|| format!("No se encontró la sesión de terminal '{}'.", session_id))?
    };

    let normalized = input.trim();
    if normalized.eq_ignore_ascii_case("CTRL+C") || input == "\x03" {
        if let Ok(mut ch) = session.child.lock() {
            let _ = ch.kill();
        }
        let echo_ev = if let Ok(mut st) = session.state.lock() {
            append_capped_output(&mut st.output, "^C\n");
            let duration_ms = st.started.elapsed().as_millis().min(u32::MAX as u128) as u32;
            st.event_sink.as_ref().map(|s| {
                (
                    Arc::clone(s),
                    TerminalStreamEvent {
                        session_id: st.session_id.clone(),
                        chunk: "^C\n".to_string(),
                        is_stderr: false,
                        waiting_for_input: false,
                        is_finished: false,
                        exit_code: None,
                        duration_ms,
                    },
                )
            })
        } else {
            None
        };
        if let Some((s, ev)) = echo_ev {
            s(ev);
        }
    } else if normalized.eq_ignore_ascii_case("CTRL+D") || input == "\x04" {
        if let Ok(mut sin) = session.stdin.lock() {
            *sin = None;
        }
    } else {
        let payload = if append_newline {
            format!("{}\n", input)
        } else {
            input.to_string()
        };
        {
            let mut sin_guard = session
                .stdin
                .lock()
                .map_err(|_| anyhow::anyhow!("Error accediendo a stdin de la sesión"))?;
            let Some(stdin_pipe) = sin_guard.as_mut() else {
                bail!("La sesión '{}' ya cerró su entrada estándar.", session_id);
            };
            stdin_pipe
                .write_all(payload.as_bytes())
                .context("Error escribiendo en stdin del proceso")?;
            stdin_pipe.flush()?;
        }
        let echo_line = if payload.ends_with('\n') {
            format!("» {}", payload)
        } else {
            format!("» {}\n", payload)
        };
        let echo_ev = if let Ok(mut st) = session.state.lock() {
            append_capped_output(&mut st.output, &echo_line);
            st.waiting_for_input = false;
            st.last_output_at = Instant::now();
            let duration_ms = st.started.elapsed().as_millis().min(u32::MAX as u128) as u32;
            st.event_sink.as_ref().map(|s| {
                (
                    Arc::clone(s),
                    TerminalStreamEvent {
                        session_id: st.session_id.clone(),
                        chunk: echo_line,
                        is_stderr: false,
                        waiting_for_input: false,
                        is_finished: false,
                        exit_code: None,
                        duration_ms,
                    },
                )
            })
        } else {
            None
        };
        if let Some((s, ev)) = echo_ev {
            s(ev);
        }
    }

    if wait_ms > 0 {
        let deadline = Instant::now() + Duration::from_millis(wait_ms);
        while Instant::now() < deadline {
            if let Ok(st) = session.state.lock() {
                if !st.is_running || st.waiting_for_input {
                    break;
                }
            }
            std::thread::sleep(Duration::from_millis(50));
        }
    }

    get_terminal_session_status(&session)
}

fn get_terminal_session_status(session: &InteractiveTerminalSession) -> Result<TerminalSessionStatus> {
    let st = session
        .state
        .lock()
        .map_err(|_| anyhow::anyhow!("No se pudo leer estado de la sesión"))?;
    Ok(TerminalSessionStatus {
        session_id: st.session_id.clone(),
        command: st.command.clone(),
        is_running: st.is_running,
        waiting_for_input: st.waiting_for_input,
        exit_code: st.exit_code,
        output_tail: tail_output(&st.output, 6000),
        duration_ms: st.started.elapsed().as_millis().min(u32::MAX as u128) as u32,
    })
}

/// Detiene a la fuerza una sesión interactiva activa.
pub fn stop_terminal_session(session_id: &str) -> Result<()> {
    let session = {
        let map = terminal_sessions_lock()
            .lock()
            .map_err(|_| anyhow::anyhow!("No se pudo acceder a las sesiones"))?;
        map.get(session_id)
            .cloned()
            .with_context(|| format!("No se encontró la sesión '{}'.", session_id))?
    };
    if let Ok(mut ch) = session.child.lock() {
        let _ = ch.kill();
    }
    Ok(())
}

/// Lista las sesiones de terminal activas (o recién terminadas) para que usuario y AI compartan visibilidad.
pub fn list_active_terminal_sessions() -> Vec<TerminalSessionStatus> {
    let Ok(map) = terminal_sessions_lock().lock() else {
        return Vec::new();
    };
    let mut list: Vec<TerminalSessionStatus> = map
        .values()
        .filter_map(|s| get_terminal_session_status(s).ok())
        .filter(|st| st.is_running)
        .collect();
    list.sort_by(|a, b| b.session_id.cmp(&a.session_id));
    list
}

/// Ejecuta un comando para la AI devolviendo salida final O pausando en `WaitingForInput` si pide `y/n`.
pub fn run_terminal_session_for_ai(
    project_dir: &Path,
    command: &str,
    timeout_secs: u32,
) -> Result<AiTerminalStepOutcome> {
    let trimmed = command.trim();
    if trimmed.is_empty() {
        bail!("El comando de terminal no puede estar vacío.");
    }
    let cfg = get_linux_runtime_config()
        .context("El runtime Android de Linux aún no ha sido inicializado.")?;
    let cmd = prepare_proot_command(&cfg, project_dir, trimmed)?;
    let session = spawn_interactive_session_from_command(cmd, trimmed, None)?;

    let limit = Duration::from_secs(timeout_secs.clamp(2, 180) as u64);
    let started = Instant::now();

    loop {
        if let Ok(st) = session.state.lock() {
            let duration_ms = st.started.elapsed().as_millis().min(u32::MAX as u128) as u32;
            if !st.is_running {
                return Ok(AiTerminalStepOutcome::Finished {
                    exit_code: st.exit_code.unwrap_or(-1),
                    output: st.output.clone(),
                    duration_ms,
                });
            }
            if st.waiting_for_input {
                return Ok(AiTerminalStepOutcome::WaitingForInput {
                    session_id: st.session_id.clone(),
                    output: tail_output(&st.output, 6000),
                    duration_ms,
                });
            }
        }

        if started.elapsed() >= limit {
            if let Ok(mut ch) = session.child.lock() {
                let _ = ch.kill();
            }
            std::thread::sleep(Duration::from_millis(80));
            let output = session
                .state
                .lock()
                .map(|st| st.output.clone())
                .unwrap_or_default();
            return Ok(AiTerminalStepOutcome::TimedOut {
                output,
                duration_ms: started.elapsed().as_millis().min(u32::MAX as u128) as u32,
            });
        }

        std::thread::sleep(Duration::from_millis(50));
    }
}

fn read_capped_stream<R: Read + Send + 'static>(mut reader: R) -> std::thread::JoinHandle<String> {
    std::thread::spawn(move || {
        let mut buf = Vec::new();
        let mut chunk = [0u8; 4096];
        let mut truncated = false;
        while let Ok(n) = reader.read(&mut chunk) {
            if n == 0 {
                break;
            }
            if buf.len() < MAX_OUTPUT_BYTES {
                let remaining = MAX_OUTPUT_BYTES - buf.len();
                let take = n.min(remaining);
                buf.extend_from_slice(&chunk[..take]);
                if take < n {
                    truncated = true;
                }
            } else {
                truncated = true;
            }
        }
        let mut text = String::from_utf8_lossy(&buf).to_string();
        if truncated {
            text.push_str("\n... [salida truncada a 64 KB] ...");
        }
        text
    })
}

/// Ejecuta un comando dentro de Alpine Linux (PRoot) con proyecto montado en `/workspace`.
pub fn run_linux_command(
    project_dir: &Path,
    command: &str,
    timeout_secs: u32,
) -> Result<LinuxCommandResult> {
    let trimmed = command.trim();
    if trimmed.is_empty() {
        bail!("El comando de terminal no puede estar vacío.");
    }

    let cfg = get_linux_runtime_config()
        .context("El runtime Android de Linux aún no ha sido inicializado.")?;

    let mut cmd = prepare_proot_command(&cfg, project_dir, trimmed)?;
    cmd.stdout(Stdio::piped()).stderr(Stdio::piped());

    let started = Instant::now();
    let mut child = cmd
        .spawn()
        .context("Error al iniciar el proceso PRoot en Android")?;

    let stdout_handle = child.stdout.take().map(read_capped_stream);
    let stderr_handle = child.stderr.take().map(read_capped_stream);

    let limit = Duration::from_secs(timeout_secs.clamp(2, 300) as u64);
    let mut timed_out = false;
    let mut exit_code = -1;

    loop {
        match child.try_wait()? {
            Some(status) => {
                exit_code = status.code().unwrap_or(-1);
                break;
            }
            None => {
                if started.elapsed() >= limit {
                    timed_out = true;
                    let _ = child.kill();
                    let _ = child.wait();
                    break;
                }
                std::thread::sleep(Duration::from_millis(40));
            }
        }
    }

    let stdout = stdout_handle
        .and_then(|h| h.join().ok())
        .unwrap_or_default();
    let stderr = stderr_handle
        .and_then(|h| h.join().ok())
        .unwrap_or_default();

    Ok(LinuxCommandResult {
        stdout,
        stderr,
        exit_code,
        timed_out,
        duration_ms: started.elapsed().as_millis().min(u32::MAX as u128) as u32,
    })
}

/// Inicia un servidor en segundo plano dentro de Linux (ej. `python3 -m http.server 8080`, `node server.js`).
pub fn start_linux_background_server(
    project_dir: &Path,
    command: &str,
    port: u32,
) -> Result<LinuxBackgroundServer> {
    if port < 1024 || port > 65535 {
        bail!("El puerto debe estar entre 1024 y 65535.");
    }
    let trimmed = command.trim();
    if trimmed.is_empty() {
        bail!("Debes indicar el comando para iniciar el servidor.");
    }

    let cfg = get_linux_runtime_config()
        .context("El runtime Android de Linux aún no ha sido inicializado.")?;

    let id = format!("srv_{}_{}", port, now_ms() % 100_000);
    let tmp_dir = proot_tmp_dir_for(&cfg.files_dir);
    fs::create_dir_all(&tmp_dir)?;
    let log_file_path = tmp_dir.join(format!("{}.log", id));
    let log_out = fs::File::create(&log_file_path)?;
    let log_err = log_out.try_clone()?;

    let mut cmd = prepare_proot_command(&cfg, project_dir, trimmed)?;
    cmd.stdout(Stdio::from(log_out))
        .stderr(Stdio::from(log_err));

    let mut child = cmd
        .spawn()
        .context("No se pudo iniciar el servidor Linux en segundo plano")?;

    // Espera breve para detectar errores inmediatos (ej. comando inexistente o puerto ocupado).
    std::thread::sleep(Duration::from_millis(450));
    if let Some(status) = child.try_wait()? {
        let log_preview = fs::read_to_string(&log_file_path).unwrap_or_default();
        bail!(
            "El servidor finalizó inmediatamente (código {:?}): {}",
            status.code(),
            log_preview.trim()
        );
    }

    let meta = LinuxBackgroundServer {
        id: id.clone(),
        command: trimmed.to_string(),
        port,
        url: format!("http://127.0.0.1:{}", port),
        log_path: log_file_path.to_string_lossy().to_string(),
        is_running: true,
    };

    if let Ok(mut guard) = bg_servers_lock().lock() {
        guard.push(ActiveBgServer {
            meta: meta.clone(),
            child,
        });
    }

    Ok(meta)
}

/// Lista servidores en segundo plano actualizando si siguen ejecutándose.
pub fn list_linux_background_servers() -> Vec<LinuxBackgroundServer> {
    let Ok(mut guard) = bg_servers_lock().lock() else {
        return Vec::new();
    };
    for srv in guard.iter_mut() {
        if srv.meta.is_running {
            if let Ok(Some(_)) = srv.child.try_wait() {
                srv.meta.is_running = false;
            }
        }
    }
    guard.iter().map(|s| s.meta.clone()).collect()
}

/// Detiene un servidor Linux en segundo plano por su ID.
pub fn stop_linux_background_server(server_id: &str) -> Result<()> {
    let mut guard = bg_servers_lock()
        .lock()
        .map_err(|_| anyhow::anyhow!("No se pudo acceder a la lista de servidores"))?;
    if let Some(idx) = guard.iter().position(|s| s.meta.id == server_id) {
        let mut srv = guard.remove(idx);
        let _ = srv.child.kill();
        let _ = srv.child.wait();
        Ok(())
    } else {
        bail!("No se encontró el servidor '{}'.", server_id);
    }
}

/// Lee las últimas líneas de salida/errores de un servidor en segundo plano.
pub fn read_linux_server_logs(server_id: &str) -> Result<String> {
    let log_path = {
        let guard = bg_servers_lock()
            .lock()
            .map_err(|_| anyhow::anyhow!("Error accediendo a servidores"))?;
        guard
            .iter()
            .find(|s| s.meta.id == server_id)
            .map(|s| PathBuf::from(&s.meta.log_path))
            .context("Servidor no encontrado")?
    };

    let content = fs::read_to_string(&log_path).unwrap_or_default();
    let len = content.len();
    if len > 12_000 {
        Ok(content[len - 12_000..].to_string())
    } else {
        Ok(content)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use flate2::write::GzEncoder;
    use flate2::Compression;
    use tar::Builder;

    #[test]
    fn builds_expected_proot_command_arguments() {
        let args = build_proot_args(
            Path::new("/data/files/linux_rootfs"),
            Path::new("/data/projects/app1"),
            "node -v",
        );
        assert!(args.contains(&"--link2symlink".to_string()));
        assert!(args.contains(&"-0".to_string()));
        assert!(args.contains(&"/data/projects/app1:/workspace".to_string()));
        assert_eq!(args.last().unwrap(), "node -v");
    }

    #[test]
    fn detects_interactive_yes_no_prompts() {
        assert!(looks_like_interactive_prompt("Do you want to continue? [Y/n] "));
        assert!(looks_like_interactive_prompt("Overwrite file? (y/n) "));
        assert!(looks_like_interactive_prompt("Enter project name: "));
        assert!(!looks_like_interactive_prompt("Installing packages...\nDone\n"));
    }

    #[test]
    fn interactive_session_handles_stdin_prompt_and_response() {
        let mut cmd = Command::new("/bin/sh");
        cmd.args([
            "-c",
            "printf 'Continuar? [y/n] '; read ans; echo \"elegido:$ans\"",
        ]);
        let session = spawn_interactive_session_from_command(cmd, "prompt_test", None).unwrap();
        let sid = session.state.lock().unwrap().session_id.clone();

        // Espera brevemente a que aparezca el prompt y luego envía "y".
        std::thread::sleep(Duration::from_millis(500));
        let st = send_terminal_session_input(&sid, "y", true, 1500).unwrap();
        assert!(!st.is_running);
        assert_eq!(st.exit_code, Some(0));
        assert!(st.output_tail.contains("elegido:y"));
    }

    #[test]
    fn extracts_tarball_and_creates_alpine_markers() {
        let tmp = std::env::temp_dir().join(format!("amber_rootfs_test_{}", now_ms()));
        fs::create_dir_all(&tmp).unwrap();
        let tarball = tmp.join("mini.tar.gz");

        {
            let gz = fs::File::create(&tarball).unwrap();
            let enc = GzEncoder::new(gz, Compression::default());
            let mut tar = Builder::new(enc);

            let mut header = tar::Header::new_gnu();
            let content = b"#!/bin/sh\necho ok\n";
            header.set_size(content.len() as u64);
            header.set_mode(0o755);
            header.set_cksum();
            tar.append_data(&mut header, "bin/sh", &content[..]).unwrap();
            tar.finish().unwrap();
        }

        install_alpine_rootfs_from_tarball(&tmp, &tarball).unwrap();
        assert!(is_rootfs_ready(&tmp));
        assert!(rootfs_dir_for(&tmp)
            .join("etc/resolv.conf")
            .exists());
        assert!(rootfs_dir_for(&tmp)
            .join("etc/apk/repositories")
            .exists());

        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn has_proot_binaries_requires_talloc_and_android_shmem() {
        let tmp = std::env::temp_dir().join(format!("amber_proot_bins_test_{}", now_ms()));
        fs::create_dir_all(&tmp).unwrap();

        fs::write(tmp.join("libproot.so"), b"elf").unwrap();
        fs::write(tmp.join("libproot_loader.so"), b"elf").unwrap();
        fs::write(tmp.join("libtalloc.so"), b"elf").unwrap();
        assert!(!has_proot_binaries(&tmp));

        fs::write(tmp.join("libandroid-shmem.so"), b"elf").unwrap();
        assert!(has_proot_binaries(&tmp));

        let _ = fs::remove_dir_all(&tmp);
    }
}
