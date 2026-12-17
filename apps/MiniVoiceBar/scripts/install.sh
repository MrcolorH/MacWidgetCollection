#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MiniVoiceBar"
APP_BUNDLE="${ROOT_DIR}/build/${APP_NAME}.app"
TARGET_APP="/Applications/${APP_NAME}.app"

if [[ ! -d "${APP_BUNDLE}" ]]; then
    echo "⚠️ 未检测到构建产物，先执行独立构建..."
    "${ROOT_DIR}/scripts/build.sh"
fi

echo "==> 关闭旧进程并覆盖安装到 ${TARGET_APP} ..."
killall "${APP_NAME}" 2>/dev/null || true
sleep 0.3
rm -rf "${TARGET_APP}"
cp -R "${APP_BUNDLE}" "${TARGET_APP}"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "${TARGET_APP}" || true

echo "==> 已覆盖安装到 ${TARGET_APP}"
echo "🚀 正在启动 ${APP_NAME}..."
open -a "${TARGET_APP}"
