#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MiniVoiceBar"
CERT_NAME="${SIGN_IDENTITY:-MiniVoiceBar Local Sign}"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
MACOS_DIR="${APP_BUNDLE}/Contents/MacOS"
RESOURCES_DIR="${APP_BUNDLE}/Contents/Resources"

echo "==> 清理旧构建产物..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

echo "==> 编译 MiniVoiceBar 独立版 Swift 源码..."
SWIFT_FILES=()
while IFS= read -r file; do
    SWIFT_FILES+=("$file")
done < <(find "${ROOT_DIR}/Sources" -name '*.swift' | sort)
SWIFT_FILES+=("${ROOT_DIR}/StandaloneEntry.swift")

xcrun -sdk macosx swiftc \
    -O \
    -parse-as-library \
    -framework AppKit \
    -framework SwiftUI \
    -framework Combine \
    -framework CoreGraphics \
    -framework CoreAudio \
    -framework ApplicationServices \
    "${SWIFT_FILES[@]}" \
    -o "${MACOS_DIR}/${APP_NAME}"

echo "==> 写入 Info.plist 与应用图标..."
cp "${ROOT_DIR}/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
if [[ -f "${ROOT_DIR}/Resources/AppIcon.icns" ]]; then
    cp "${ROOT_DIR}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi

if command -v codesign >/dev/null 2>&1; then
    if security find-identity -v -p codesigning 2>/dev/null | grep -Fq "\"${CERT_NAME}\""; then
        echo "==> 使用固定本地证书签名: ${CERT_NAME}"
        codesign --force --deep --sign "${CERT_NAME}" "${APP_BUNDLE}"
    else
        echo "==> 未检测到固定证书「${CERT_NAME}」，回退使用临时 Ad-hoc 签名..."
        codesign --force --deep --sign - "${APP_BUNDLE}"
    fi
fi

echo "==> 构建完成: ${APP_BUNDLE}"
ls -la "${MACOS_DIR}/${APP_NAME}"

if [[ "${1:-}" == "--install" ]]; then
    "${ROOT_DIR}/scripts/install.sh"
fi
