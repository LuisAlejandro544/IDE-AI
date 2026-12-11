#!/usr/bin/env bash
# Script `build_debug_apk.sh`:
# Orquesta la compilación completa del APK Debug (32 y 64 bits) de AmberCode IDE:
# 1. Descarga dependencias de Flutter/Dart (`flutter pub get`).
# 2. Genera los puentes FFI entre Rust y Dart (`flutter_rust_bridge_codegen generate`).
# 3. Ejecuta las pruebas y verificación de Rust (`rust_unit_tests.sh`).
# 4. Ejecuta análisis estático y pruebas en Flutter (`flutter analyze`, `flutter test`).
# 5. Prepara Gradle Wrapper y compila el APK Debug con soporte 32/64 bits (`flutter build apk --debug`).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${APP_ROOT}"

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
