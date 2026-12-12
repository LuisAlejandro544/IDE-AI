#!/usr/bin/env bash
# Script `setup_linux_env.sh`:
# Prepara el entorno Linux real (PRoot + Alpine Linux) para Android ARM de 32 y 64 bits:
# 1. Descarga `proot` y `libtalloc` desde el repositorio oficial de Termux para `aarch64` y `arm`,
#    parchea la referencia ELF `libtalloc.so.2\0` -> `libtalloc.so\0\0\0` manteniendo exactamente
#    la misma longitud en bytes (sin alterar alineación de 16 KB ni headers) y los coloca en
#    `android/app/src/main/jniLibs/{arm64-v8a,armeabi-v7a}/` para cumplir con W^X en Android 10+.
# 2. Descarga las imágenes `alpine-minirootfs` estables más recientes para `aarch64` y `armv7`
#    en `mobile_app/assets/linux/` para que Rust las extraiga al primer uso en el teléfono.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
JNILIBS_DIR="${APP_ROOT}/android/app/src/main/jniLibs"
ASSETS_LINUX_DIR="${APP_ROOT}/assets/linux"
WORK_DIR="${RUNNER_TEMP:-/tmp}/ambercode-linux-setup"

mkdir -p "${JNILIBS_DIR}/arm64-v8a" "${JNILIBS_DIR}/armeabi-v7a" "${ASSETS_LINUX_DIR}" "${WORK_DIR}"

check_cached() {
  [[ -s "${JNILIBS_DIR}/arm64-v8a/libproot.so" ]] &&
  [[ -s "${JNILIBS_DIR}/arm64-v8a/libtalloc.so" ]] &&
  [[ -s "${JNILIBS_DIR}/arm64-v8a/libandroid-shmem.so" ]] &&
  [[ -s "${JNILIBS_DIR}/arm64-v8a/libproot_loader.so" ]] &&
  [[ -s "${JNILIBS_DIR}/armeabi-v7a/libproot.so" ]] &&
  [[ -s "${JNILIBS_DIR}/armeabi-v7a/libtalloc.so" ]] &&
  [[ -s "${JNILIBS_DIR}/armeabi-v7a/libandroid-shmem.so" ]] &&
  [[ -s "${JNILIBS_DIR}/armeabi-v7a/libproot_loader.so" ]] &&
  [[ -s "${ASSETS_LINUX_DIR}/alpine-minirootfs-arm64.tar.gz" ]] &&
  [[ -s "${ASSETS_LINUX_DIR}/alpine-minirootfs-arm32.tar.gz" ]]
}

if check_cached; then
  echo "==> Entorno Linux (PRoot ARM64/ARM32 + Alpine minirootfs) ya presente en caché"
  exit 0
fi

echo "==> Descargando PRoot + talloc + libandroid-shmem (ARM 64 y 32 bits) y Alpine minirootfs..."

python3 - "${JNILIBS_DIR}" "${ASSETS_LINUX_DIR}" "${WORK_DIR}" <<'PYEOF'
import gzip
import lzma
import os
import re
import shutil
import subprocess
import sys
import urllib.request

jnilibs_dir, assets_dir, work_dir = sys.argv[1:4]
TERMUX_REPO = "https://packages.termux.dev/apt/termux-main"
ALPINE_BASE = "https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases"

def fetch_bytes(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "AmberCode-CI/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read()

def fetch_termux_packages(termux_arch: str) -> str:
    base = f"{TERMUX_REPO}/dists/stable/main/binary-{termux_arch}"
    for suffix, decoder in [
        ("Packages.xz", lzma.decompress),
        ("Packages.gz", gzip.decompress),
        ("Packages", lambda b: b),
    ]:
        try:
            raw = fetch_bytes(f"{base}/{suffix}")
            return decoder(raw).decode("utf-8", errors="replace")
        except Exception:
            continue
    raise RuntimeError(f"No se pudo descargar el índice Packages de Termux para {termux_arch}")

def find_deb_filename(packages_text: str, candidate_names: list[str]) -> str:
    current_pkg = None
    current_file = None
    matches = {}
    for line in packages_text.splitlines():
        if not line.strip():
            if current_pkg in candidate_names and current_file:
                matches[current_pkg] = current_file
            current_pkg = None
            current_file = None
            continue
        if line.startswith("Package: "):
            current_pkg = line.split(": ", 1)[1].strip()
        elif line.startswith("Filename: "):
            current_file = line.split(": ", 1)[1].strip()
    if current_pkg in candidate_names and current_file:
        matches[current_pkg] = current_file
    for name in candidate_names:
        if name in matches:
            return matches[name]
    raise RuntimeError(f"No se encontró paquete {candidate_names} en índice Termux")

def patch_talloc_soname(data: bytes) -> bytes:
    old = b"libtalloc.so.2\x00"
    new = b"libtalloc.so\x00\x00\x00"
    assert len(old) == len(new)
    return data.replace(old, new)

def find_real_file(root: str, exact_names: list[str] = None, prefixes: list[str] = None) -> str | None:
    exact_names = exact_names or []
    prefixes = prefixes or []
    for dirpath, _, filenames in os.walk(root):
        for fname in filenames:
            matched = (fname in exact_names) or any(fname.startswith(p) for p in prefixes)
            if matched:
                full = os.path.join(dirpath, fname)
                real = os.path.realpath(full)
                if os.path.isfile(real):
                    return real
    return None

for termux_arch, abi_dir in [("aarch64", "arm64-v8a"), ("arm", "armeabi-v7a")]:
    print(f"==> Procesando Termux PRoot para {abi_dir} ({termux_arch})")
    pkg_index = fetch_termux_packages(termux_arch)
    proot_rel = find_deb_filename(pkg_index, ["proot"])
    talloc_rel = find_deb_filename(pkg_index, ["libtalloc", "talloc"])
    shmem_rel = find_deb_filename(pkg_index, ["libandroid-shmem"])

    extract_dir = os.path.join(work_dir, f"extract-{abi_dir}")
    shutil.rmtree(extract_dir, ignore_errors=True)
    os.makedirs(extract_dir, exist_ok=True)

    for label, rel in [("proot", proot_rel), ("talloc", talloc_rel), ("shmem", shmem_rel)]:
        deb_path = os.path.join(work_dir, f"{label}-{abi_dir}.deb")
        with open(deb_path, "wb") as f:
            f.write(fetch_bytes(f"{TERMUX_REPO}/{rel}"))
        subprocess.run(["dpkg-deb", "-x", deb_path, extract_dir], check=True)

    out_abi_dir = os.path.join(jnilibs_dir, abi_dir)
    os.makedirs(out_abi_dir, exist_ok=True)

    proot_bin = find_real_file(extract_dir, exact_names=["proot"])
    loader_bin = find_real_file(extract_dir, exact_names=["loader"])
    loader32_bin = find_real_file(extract_dir, exact_names=["loader32"])
    talloc_bin = find_real_file(
        extract_dir,
        exact_names=["libtalloc.so.2", "libtalloc.so"],
        prefixes=["libtalloc.so.2."],
    )
    shmem_bin = find_real_file(
        extract_dir,
        exact_names=["libandroid-shmem.so"],
        prefixes=["libandroid-shmem.so."],
    )

    if not proot_bin or not loader_bin or not talloc_bin or not shmem_bin:
        raise RuntimeError(
            f"Faltan binarios en {abi_dir}: proot={proot_bin}, loader={loader_bin}, talloc={talloc_bin}, shmem={shmem_bin}"
        )

    with open(proot_bin, "rb") as f:
        proot_bytes = patch_talloc_soname(f.read())
    with open(os.path.join(out_abi_dir, "libproot.so"), "wb") as f:
        f.write(proot_bytes)
    os.chmod(os.path.join(out_abi_dir, "libproot.so"), 0o755)

    with open(talloc_bin, "rb") as f:
        talloc_bytes = patch_talloc_soname(f.read())
    with open(os.path.join(out_abi_dir, "libtalloc.so"), "wb") as f:
        f.write(talloc_bytes)
    os.chmod(os.path.join(out_abi_dir, "libtalloc.so"), 0o755)

    shutil.copy2(shmem_bin, os.path.join(out_abi_dir, "libandroid-shmem.so"))
    os.chmod(os.path.join(out_abi_dir, "libandroid-shmem.so"), 0o755)

    shutil.copy2(loader_bin, os.path.join(out_abi_dir, "libproot_loader.so"))
    os.chmod(os.path.join(out_abi_dir, "libproot_loader.so"), 0o755)

    if loader32_bin and os.path.exists(loader32_bin):
        shutil.copy2(loader32_bin, os.path.join(out_abi_dir, "libproot_loader32.so"))
        os.chmod(os.path.join(out_abi_dir, "libproot_loader32.so"), 0o755)

for alpine_arch, out_name in [
    ("aarch64", "alpine-minirootfs-arm64.tar.gz"),
    ("armv7", "alpine-minirootfs-arm32.tar.gz"),
]:
    out_path = os.path.join(assets_dir, out_name)
    if os.path.exists(out_path) and os.path.getsize(out_path) > 100_000:
        print(f"==> {out_name} ya descargado")
        continue
    print(f"==> Descargando Alpine minirootfs ({alpine_arch})")
    releases_yaml = fetch_bytes(f"{ALPINE_BASE}/{alpine_arch}/latest-releases.yaml").decode("utf-8")
    m = re.search(rf"file:\s*(alpine-minirootfs-[^\s]+-{alpine_arch}\.tar\.gz)", releases_yaml)
    if not m:
        raise RuntimeError(f"No se encontró alpine-minirootfs para {alpine_arch} en latest-releases.yaml")
    tar_name = m.group(1)
    tar_bytes = fetch_bytes(f"{ALPINE_BASE}/{alpine_arch}/{tar_name}")
    with open(out_path, "wb") as f:
        f.write(tar_bytes)
    print(f"==> Guardado {out_name} ({len(tar_bytes)} bytes)")
PYEOF

echo "==> Binarios Linux y Alpine minirootfs listos:"
ls -lh "${JNILIBS_DIR}/arm64-v8a/" "${JNILIBS_DIR}/armeabi-v7a/" "${ASSETS_LINUX_DIR}/"
