#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CERT_NAME="MiniVoiceBar Local Sign"
FIRST_TIME_SETUP=0

echo "=========================================="
echo "   MiniVoiceBar 一键证书配置与覆盖部署"
echo "=========================================="
echo ""

# 1. 检查固定本地签名证书是否已导入并受信任
if security find-identity -v -p codesigning 2>/dev/null | grep -Fq "\"${CERT_NAME}\""; then
    echo "✅ 已检测到固定签名证书「${CERT_NAME}」，跳过证书导入（不会重置辅助功能权限）。"
else
    FIRST_TIME_SETUP=1
    bash "${ROOT_DIR}/scripts/setup_cert.sh"
    echo ""
    echo "🧹 正在清理旧版临时签名遗留的辅助功能缓存..."
    tccutil reset Accessibility com.local.MiniVoiceBar || true
fi

echo ""
echo "🔨 正在编译、签名并覆盖安装到 /Applications/MiniVoiceBar.app ..."
bash "${ROOT_DIR}/scripts/build.sh" --install

if [[ "${FIRST_TIME_SETUP}" -eq 1 ]]; then
    echo ""
    echo "=========================================="
    echo "📌 最后一步（仅需做这一次，以后更新不再掉权限）："
    echo "   1. 即将自动打开「系统设置 → 辅助功能」"
    echo "   2. 如果列表里还有旧的 MiniVoiceBar，先点左下角「-」删掉"
    echo "   3. 点左下角「+」，选择 /Applications/MiniVoiceBar.app 并打开开关"
    echo "=========================================="
    open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
else
    echo ""
    echo "✅ 更新完成！由于使用了固定证书签名，辅助功能权限已自动保留，可直接点击测试。"
fi

echo ""
read -n 1 -s -r -p "按任意键关闭此窗口..."
echo ""
