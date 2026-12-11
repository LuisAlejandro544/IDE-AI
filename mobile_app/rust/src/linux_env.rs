//! Módulo `linux_env`: Motor nativo del entorno Linux real (PRoot + Alpine Linux) en Rust.
//! Su lógica gestiona:
//! 1. Descompresión segura de `alpine-minirootfs` en el almacenamiento privado de la app (`filesDir`)
//!    usando `flate2` + `tar`, configurando DNS (`/etc/resolv.conf`) y repositorios `apk`.
//! 2. Ejecución de comandos Linux reales vía `libproot.so` (`nativeLibraryDir`) con montaje directo
//!    del proyecto activo en `/workspace`, cumpliendo con las políticas W^X de Android 10+.
//! 3. Gestión de servidores dev en segundo plano (`node`, `python`, `vite`, etc.) con logs y puertos
//!    para conectarlos directamente al WebView de Vista Previa.

use anyhow::{bail, Context, Result};
use flate2::read::GzDecoder;
use once_cell::sync::OnceCell;
use std::fs;
use std::io::Read;
use std::path::{Component, Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Mutex, RwLock};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use tar::{Archive, EntryType};

pub use crate::api::models::{LinuxBackgroundServer, LinuxCommandResult, LinuxStatus};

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

static RUNTIME_CFG: OnceCell<RwLock<Option<LinuxRuntimeConfig>>> = OnceCell::new();
static BG_SERVERS: OnceCell<Mutex<Vec<ActiveBgServer>>> = OnceCell::new();

fn cfg_lock() -> &'static RwLock<Option<LinuxRuntimeConfig>> {
    RUNTIME_CFG.get_or_init(|| RwLock::new(None))
}

fn bg_servers_lock() -> &'static Mutex<Vec<ActiveBgServer>> {
    BG_SERVERS.get_or_init(|| Mutex::new(Vec::new()))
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
    cmd.env(
        "PATH",
        "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
    );
    cmd.env_remove("LD_PRELOAD");
    Ok(cmd)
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
}
