#!/usr/bin/env bash
# Script `rust_unit_tests.sh`:
# Descarga las dependencias de Rust en la caché de Cargo, valida la compilación (`cargo check`)
# y ejecuta las pruebas unitarias (`cargo test`) usando un directorio temporal aislado
# para no ensuciar `rust/target` (reservado para caché NDK de Android).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUST_DIR="$(cd "${SCRIPT_DIR}/../rust" && pwd)"
UNIT_TARGET_DIR="${RUNNER_TEMP:-/tmp}/ambercode-rust-unit-target"

cd "${RUST_DIR}"

echo "==> Descargando dependencias de Rust (cargo fetch)"
cargo fetch

echo "==> Verificando sintaxis y tipos de Rust (cargo check)"
CARGO_TARGET_DIR="${UNIT_TARGET_DIR}" cargo check --all-targets

echo "==> Ejecutando pruebas unitarias de Rust (cargo test)"
CARGO_TARGET_DIR="${UNIT_TARGET_DIR}" cargo test

echo "==> Limpiando compilación temporal de pruebas unitarias"
CARGO_TARGET_DIR="${UNIT_TARGET_DIR}" cargo clean
rm -rf "${UNIT_TARGET_DIR}"
