#!/usr/bin/env bash
# Script `build_debug_apk.sh`:
# Orquesta la compilación completa de los 2 APKs Debug ARM (32 bits y 64 bits) de AmberCode IDE:
# 1. Instala `flutter_rust_bridge_codegen` si no está en la caché de Cargo.
# 2. Descarga dependencias de Flutter/Dart (`flutter pub get`).
# 3. Genera los puentes FFI entre Rust y Dart (`flutter_rust_bridge_codegen generate`).
# 4. Descarga crates, verifica y ejecuta las pruebas unitarias de Rust (`rust_unit_tests.sh`).
# 5. Ejecuta análisis estático y pruebas unitarias en Flutter (`flutter analyze`, `flutter test`).
# 6. Prepara el entorno Linux embebido PRoot + Alpine ARM32/ARM64 (`setup_linux_env.sh`).
# 7. Prepara Gradle Wrapper y compila los APKs Debug separados para `armeabi-v7a` y `arm64-v8a` (omitiendo x86/x86_64).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${APP_ROOT}"

if ! command -v flutter_rust_bridge_codegen >/dev/null 2>&1; then
  echo "==> Instalando flutter_rust_bridge_codegen 2.13.0 vía cargo-binstall"
  cargo binstall --no-confirm flutter_rust_bridge_codegen@2.13.0
fi

echo "==> [1/7] Descargando dependencias de Flutter y Dart"
flutter pub get

echo "==> [2/7] Generando puentes FFI Flutter <-> Rust"
flutter_rust_bridge_codegen generate

echo "==> [3/7] Descargando crates, verificando y testeando motor Rust"
bash "${SCRIPT_DIR}/rust_unit_tests.sh"

echo "==> [4/7] Analizando y ejecutando pruebas unitarias de Flutter"
flutter analyze
flutter test

echo "==> [5/7] Preparando entorno Linux (PRoot + Alpine ARM 32 y 64 bits)"
bash "${SCRIPT_DIR}/setup_linux_env.sh"

echo "==> [6/7] Preparando entorno Android Gradle"
bash "${SCRIPT_DIR}/prepare_android_gradle.sh"

echo "==> [7/7] Compilando APKs Debug divididos (ARM 32 y 64 bits, sin arquitecturas de PC)"
rm -rf "${APP_ROOT}/android/app/src/main/jniLibs/x86" "${APP_ROOT}/android/app/src/main/jniLibs/x86_64"
flutter build apk --debug --split-per-abi --target-platform android-arm,android-arm64

APK_64_PATH="${APP_ROOT}/build/app/outputs/flutter-apk/app-arm64-v8a-debug.apk"
APK_32_PATH="${APP_ROOT}/build/app/outputs/flutter-apk/app-armeabi-v7a-debug.apk"

if [[ ! -f "${APK_64_PATH}" ]]; then
  echo "Error: No se generó el APK de 64 bits en ${APK_64_PATH}" >&2
  exit 1
fi

if [[ ! -f "${APK_32_PATH}" ]]; then
  echo "Error: No se generó el APK de 32 bits en ${APK_32_PATH}" >&2
  exit 1
fi

echo "==> APKs Debug compilados correctamente:"
ls -lh "${APK_64_PATH}" "${APK_32_PATH}"
