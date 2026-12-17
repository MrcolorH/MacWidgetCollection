#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CERT_NAME="MiniVoiceBar Local Sign"
KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning 2>/dev/null | grep -Fq "\"${CERT_NAME}\""; then
    echo "✅ 已检测到固定签名证书「${CERT_NAME}」，无需重复生成。"
    exit 0
fi

echo "🔐 正在生成并导入固定本地签名证书「${CERT_NAME}」..."
TMP_DIR=$(mktemp -d)
trap 'rm -rf "${TMP_DIR}"' EXIT

openssl req -new -x509 -newkey rsa:2048 -nodes \
    -keyout "${TMP_DIR}/cert.key" \
    -out "${TMP_DIR}/cert.cer" \
    -days 3650 \
    -config "${ROOT_DIR}/Signing/codesign.cnf" >/dev/null 2>&1

openssl pkcs12 -legacy -export \
    -out "${TMP_DIR}/cert.p12" \
    -inkey "${TMP_DIR}/cert.key" \
    -in "${TMP_DIR}/cert.cer" \
    -passout pass:minivoicebar >/dev/null 2>&1

security import "${TMP_DIR}/cert.p12" \
    -k "${KEYCHAIN}" \
    -P "minivoicebar" \
    -T /usr/bin/codesign \
    -T /usr/bin/security >/dev/null 2>&1 || true

security add-trusted-cert \
    -r trustRoot \
    -p codeSign \
    -k "${KEYCHAIN}" \
    "${TMP_DIR}/cert.cer" >/dev/null 2>&1 || true

echo "✅ 固定证书已导入并设为代码签名信任！"
