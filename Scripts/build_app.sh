#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${CONFIG:-release}"
APP_NAME="MacWatt"
BUILD_DIR="build"
APP="${BUILD_DIR}/${APP_NAME}.app"
VERSION="${VERSION:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"

ARCH_ARGS=()
if [ -n "${ARCHS:-}" ]; then
    for arch in ${ARCHS}; do
        ARCH_ARGS+=(--arch "${arch}")
    done
fi

echo "> Building ${APP_NAME} ${VERSION} (${CONFIG}${ARCHS:+ ${ARCHS}})..."
swift build -c "${CONFIG}" ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"}

BIN_PATH="$(swift build -c "${CONFIG}" ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"} --show-bin-path)"

echo "> Assembling ${APP}..."
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"

cp "${BIN_PATH}/${APP_NAME}" "${APP}/Contents/MacOS/${APP_NAME}"
cp "Resources/Info.plist" "${APP}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "${APP}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "${APP}/Contents/Info.plist"

if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "${APP}/Contents/Resources/AppIcon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "${APP}/Contents/Info.plist" >/dev/null 2>&1 || true
fi

# Ad-hoc signature so macOS treats the bundle consistently.
codesign --force --deep --sign - "${APP}" >/dev/null 2>&1 || true

echo "OK: ${APP}"

if [ -n "${ZIP_OUT:-}" ]; then
    ditto -c -k --keepParent "${APP}" "${ZIP_OUT}"
    echo "OK: ${ZIP_OUT}"
fi
