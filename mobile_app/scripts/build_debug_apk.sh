#!/usr/bin/env bash
# Script `build_debug_apk.sh`:
# Orquesta la compilación completa del APK Debug (32 y 64 bits) de AmberCode IDE:
# 1. Instala `flutter_rust_bridge_codegen` si no está en la caché de Cargo.
# 2. Descarga dependencias de Flutter/Dart (`flutter pub get`).
# 3. Genera los puentes FFI entre Rust y Dart (`flutter_rust_bridge_codegen generate`).
# 4. Descarga crates, verifica y ejecuta las pruebas unitarias de Rust (`rust_unit_tests.sh`).
# 5. Ejecuta análisis estático y pruebas unitarias en Flutter (`flutter analyze`, `flutter test`).
# 6. Prepara Gradle Wrapper y compila el APK Debug con soporte 32/64 bits (`flutter build apk --debug`).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${APP_ROOT}"

if ! command -v flutter_rust_bridge_codegen >/dev/null 2>&1; then
  echo "==> Instalando flutter_rust_bridge_codegen 2.13.0 vía cargo-binstall"
  cargo binstall -y --no-confirm flutter_rust_bridge_codegen@2.13.0
fi

echo "==> [1/6] Descargando dependencias de Flutter y Dart"
flutter pub get

echo "==> [2/6] Generando puentes FFI Flutter <-> Rust"
flutter_rust_bridge_codegen generate

echo "==> [3/6] Descargando crates, verificando y testeando motor Rust"
bash "${SCRIPT_DIR}/rust_unit_tests.sh"

echo "==> [4/6] Analizando y ejecutando pruebas unitarias de Flutter"
flutter analyze
flutter test

echo "==> [5/6] Preparando entorno Android Gradle"
bash "${SCRIPT_DIR}/prepare_android_gradle.sh"

echo "==> [6/6] Compilando APK Debug (incluye cargo-ndk para 32 y 64 bits)"
flutter build apk --debug

APK_PATH="${APP_ROOT}/build/app/outputs/flutter-apk/app-debug.apk"
if [[ ! -f "${APK_PATH}" ]]; then
  echo "Error: No se generó ${APK_PATH}" >&2
  exit 1
fi

echo "==> APK Debug compilado correctamente: ${APK_PATH}"
ls -lh "${APK_PATH}"
