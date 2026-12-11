#!/usr/bin/env bash
# Script `setup_android_sdk.sh`:
# Configura Android SDK y NDK directamente usando `sdkmanager` preinstalado en el runner,
# evitando el error de `setup-android` con el paquete obsoleto `tools`.
# Acepta licencias, instala `platform-tools` y asegura un Android NDK 27+ listo para `cargo-ndk`.

set -euo pipefail

ANDROID_SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}}"
if [[ ! -d "${ANDROID_SDK}" ]]; then
  echo "Error: No se encontró el directorio Android SDK en ${ANDROID_SDK}" >&2
  exit 1
fi

SDKMANAGER=""
for candidate in \
  "${ANDROID_SDK}/cmdline-tools/latest/bin/sdkmanager" \
  "${ANDROID_SDK}/cmdline-tools/"*/bin/sdkmanager; do
  if [[ -x "${candidate}" ]]; then
    SDKMANAGER="${candidate}"
  fi
done

if [[ -z "${SDKMANAGER}" ]]; then
  echo "Error: No se encontró sdkmanager dentro de ${ANDROID_SDK}/cmdline-tools" >&2
  exit 1
fi

echo "==> Usando sdkmanager: ${SDKMANAGER}"
echo "==> Aceptando licencias de Android SDK"
set +o pipefail
yes | "${SDKMANAGER}" --sdk_root="${ANDROID_SDK}" --licenses >/dev/null
set -o pipefail

echo "==> Verificando platform-tools"
"${SDKMANAGER}" --sdk_root="${ANDROID_SDK}" "platform-tools" >/dev/null

# Reutiliza NDK 27+ ya preinstalado en el runner o instala ndk;27.2.12479018 si falta.
NDK_DIR=""
if [[ -d "${ANDROID_SDK}/ndk" ]]; then
  NDK_DIR="$(ls -1d "${ANDROID_SDK}/ndk/"27.* "${ANDROID_SDK}/ndk/"28.* 2>/dev/null | sort -V | tail -n 1 || true)"
fi

if [[ -z "${NDK_DIR}" ]]; then
  echo "==> Instalando Android NDK 27.2.12479018"
  "${SDKMANAGER}" --sdk_root="${ANDROID_SDK}" "ndk;27.2.12479018"
  NDK_DIR="${ANDROID_SDK}/ndk/27.2.12479018"
fi

echo "==> NDK listo en: ${NDK_DIR}"

if [[ -n "${GITHUB_ENV:-}" ]]; then
  echo "ANDROID_HOME=${ANDROID_SDK}" >> "${GITHUB_ENV}"
  echo "ANDROID_SDK_ROOT=${ANDROID_SDK}" >> "${GITHUB_ENV}"
  echo "ANDROID_NDK_HOME=${NDK_DIR}" >> "${GITHUB_ENV}"
fi

if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "${ANDROID_SDK}/platform-tools" >> "${GITHUB_PATH}"
  echo "$(dirname "${SDKMANAGER}")" >> "${GITHUB_PATH}"
fi
