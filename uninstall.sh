#!/bin/bash
set -euo pipefail

# SUFE VPN uninstaller
# Usage: ./uninstall.sh [--purge-keychain]

INSTALL_SHARE="${SUFE_VPN_HOME:-$HOME/.local/share/sufe-vpn}"
INSTALL_BIN="$HOME/.local/bin/vpn"
PIDFILE="/tmp/sufe-vpn.pid"

if [ -x "$INSTALL_BIN" ] && [ -f "$PIDFILE" ]; then
  "$INSTALL_BIN" off || true
fi

rm -f "$INSTALL_BIN"
rm -rf "$INSTALL_SHARE"
echo "✔ 已移除 $INSTALL_BIN 与 $INSTALL_SHARE"

if [ "${1:-}" = "--purge-keychain" ]; then
  security delete-generic-password -a "$USER" -s "sufe-vpn-user" >/dev/null 2>&1 || true
  security delete-generic-password -a "$USER" -s "sufe-vpn" >/dev/null 2>&1 || true
  echo "✔ 已清除钥匙串中的 sufe-vpn 凭据"
else
  echo "提示: macOS 钥匙串中的账号密码已保留，如需一并删除请运行: vpn clear 或 ./uninstall.sh --purge-keychain"
fi
