#!/usr/bin/env bash
# Script `prepare_android_gradle.sh`:
# Prepara `android/local.properties` con las rutas reales de Android SDK y Flutter SDK,
# y regenera el Gradle Wrapper (`android/gradlew` + `gradle-wrapper.jar`) si no está presente
# para que `flutter build apk --debug` funcione sin intervención manual.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ANDROID_DIR="${APP_ROOT}/android"

FLUTTER_BIN="$(command -v flutter)"
FLUTTER_ROOT="$(cd "$(dirname "${FLUTTER_BIN}")/.." && pwd)"
ANDROID_SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"

if [[ -z "${ANDROID_SDK}" ]]; then
  echo "Error: ANDROID_HOME o ANDROID_SDK_ROOT no están definidos." >&2
  exit 1
fi

echo "==> Escribiendo android/local.properties"
cat > "${ANDROID_DIR}/local.properties" <<EOF
sdk.dir=${ANDROID_SDK}
flutter.sdk=${FLUTTER_ROOT}
flutter.buildMode=debug
flutter.versionName=1.0.0
flutter.versionCode=1
EOF

if [[ ! -f "${ANDROID_DIR}/gradlew" || ! -f "${ANDROID_DIR}/gradle/wrapper/gradle-wrapper.jar" ]] || ! grep -q "gradle-9.9.4-" "${ANDROID_DIR}/gradle/wrapper/gradle-wrapper.properties" 2>/dev/null; then
  echo "==> Generando Gradle Wrapper 9.9.4 en android/"
  gradle wrapper --gradle-version 9.9.4 --distribution-type bin --project-dir "${ANDROID_DIR}"
fi

chmod +x "${ANDROID_DIR}/gradlew"
echo "==> Gradle Wrapper listo en ${ANDROID_DIR}/gradlew"
