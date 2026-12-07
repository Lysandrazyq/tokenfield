#!/usr/bin/env bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
DEST_DIR="${HOME}/.gemini/config/plugins/tokenfield-quota"

mkdir -p "${DEST_DIR}/scripts" "${DEST_DIR}/skills/tokenfield-quota" "${DEST_DIR}/assets"
cp -f "${SRC_DIR}/plugin.json" "${DEST_DIR}/plugin.json"
cp -f "${SRC_DIR}/hooks.json" "${DEST_DIR}/hooks.json"
cp -f "${SRC_DIR}/README.md" "${DEST_DIR}/README.md"
cp -f "${SRC_DIR}/assets/logo.svg" "${DEST_DIR}/assets/logo.svg"
cp -f "${SRC_DIR}/scripts/sync-quota.mjs" "${DEST_DIR}/scripts/sync-quota.mjs"
cp -f "${SRC_DIR}/skills/tokenfield-quota/SKILL.md" "${DEST_DIR}/skills/tokenfield-quota/SKILL.md"
chmod +x "${DEST_DIR}/scripts/sync-quota.mjs"

PLUGIN_DATA="${HOME}/.gemini/antigravity/plugin_data/tokenfield-quota" \
  node "${DEST_DIR}/scripts/sync-quota.mjs" manual >/dev/null

echo "Installed tokenfield-quota plugin to ${DEST_DIR}"
echo "Bridge file updated: ${HOME}/.gemini/antigravity/plugin_data/tokenfield-quota/quota-bridge.json"
