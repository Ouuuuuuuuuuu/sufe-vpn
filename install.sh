#!/bin/bash
set -euo pipefail

# SUFE VPN macOS Apple Silicon (arm64) installer
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/Ouuuuuuuuuuu/sufe-vpn/main/install.sh | bash
#   ./install.sh [--local <tarball>] [--from-source]

REPO="${SUFE_VPN_REPO:-Ouuuuuuuuuuu/sufe-vpn}"
VERSION="${SUFE_VPN_VERSION:-latest}"
ASSET_NAME="sufe-vpn-macos-arm64.tar.gz"
INSTALL_SHARE="${SUFE_VPN_HOME:-$HOME/.local/share/sufe-vpn}"
INSTALL_BIN="$HOME/.local/bin"

die() { echo "✘ $*" >&2; exit 1; }

if [ "$(uname -s)" != "Darwin" ]; then
  die "本工具仅支持 macOS"
fi
if [ "$(uname -m)" != "arm64" ]; then
  die "当前预编译包仅支持 Apple 芯片 Mac (M1/M2/M3/M4, arm64)"
fi

MODE="auto"
LOCAL_TARBALL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --from-source)
      MODE="source"
      ;;
    --local)
      shift
      [ $# -gt 0 ] || die "请为 --local 指定压缩包路径"
      LOCAL_TARBALL="$1"
      MODE="local"
      ;;
    -h|--help)
      cat <<'EOF'
用法: ./install.sh [选项]
  (默认)          优先使用本地 dist/ 预编译包，否则从 GitHub Release 下载安装
  --local <file>  从指定 .tar.gz 压缩包离线安装
  --from-source   从源码编译安装（需已安装 Xcode CLT、Homebrew 及 gnutls/pkg-config）
EOF
      exit 0
      ;;
    *)
      die "未知参数: $1"
      ;;
  esac
  shift
done

SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

TMP_DIR="$(mktemp -d)"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

if [ "$MODE" = "auto" ] && [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/dist/$ASSET_NAME" ]; then
  LOCAL_TARBALL="$SCRIPT_DIR/dist/$ASSET_NAME"
  MODE="local"
fi

if [ "$MODE" = "source" ]; then
  [ -n "$SCRIPT_DIR" ] && [ -x "$SCRIPT_DIR/scripts/package-release.sh" ] \
    || die "--from-source 需要在完整仓库目录中运行"
  echo "==> 从源码编译并打包 sufe-vpn ..."
  "$SCRIPT_DIR/scripts/package-release.sh"
  LOCAL_TARBALL="$SCRIPT_DIR/dist/$ASSET_NAME"
  MODE="local"
fi

if [ "$MODE" = "auto" ]; then
  if [ "$VERSION" = "latest" ]; then
    BASE_URL="https://github.com/$REPO/releases/latest/download"
  else
    BASE_URL="https://github.com/$REPO/releases/download/$VERSION"
  fi
  LOCAL_TARBALL="$TMP_DIR/$ASSET_NAME"
  SHA_FILE="$TMP_DIR/$ASSET_NAME.sha256"
  echo "==> 正在下载 $ASSET_NAME ($REPO) ..."
  curl -fsSL -o "$LOCAL_TARBALL" "$BASE_URL/$ASSET_NAME" \
    || die "下载失败，请检查网络或确认仓库已发布 Release: $BASE_URL/$ASSET_NAME"
  if curl -fsSL -o "$SHA_FILE" "$BASE_URL/$ASSET_NAME.sha256" 2>/dev/null; then
    echo "==> 校验 SHA-256 ..."
    (cd "$TMP_DIR" && shasum -a 256 -c "$ASSET_NAME.sha256")
  fi
fi

[ -f "$LOCAL_TARBALL" ] || die "找不到安装包: $LOCAL_TARBALL"

echo "==> 解压并安装到 $INSTALL_SHARE ..."
tar -xzf "$LOCAL_TARBALL" -C "$TMP_DIR"
BUNDLE_DIR="$TMP_DIR/sufe-vpn-macos-arm64"
[ -d "$BUNDLE_DIR" ] || die "安装包格式无效（缺少 sufe-vpn-macos-arm64 目录）"

rm -rf "$INSTALL_SHARE"
mkdir -p "$(dirname "$INSTALL_SHARE")" "$INSTALL_BIN"
mv "$BUNDLE_DIR" "$INSTALL_SHARE"
cp "$INSTALL_SHARE/bin/vpn" "$INSTALL_BIN/vpn"
chmod 755 "$INSTALL_BIN/vpn" "$INSTALL_SHARE/bin/openconnect" "$INSTALL_SHARE/vpnc-script"

# Remove macOS quarantine attributes so Gatekeeper does not block downloaded binaries
xattr -dr com.apple.quarantine "$INSTALL_SHARE" "$INSTALL_BIN/vpn" 2>/dev/null || true

# Ensure ~/.local/bin is in PATH for zsh login shells
ZPROFILE="$HOME/.zprofile"
if ! grep -qs '\.local/bin' "$ZPROFILE" 2>/dev/null; then
  printf '\n# Added by sufe-vpn installer\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$ZPROFILE"
  echo "==> 已将 ~/.local/bin 添加到 $ZPROFILE"
fi

echo
echo "✔ 安装完成！"
echo "请按以下步骤开始使用："
echo "  1. 让终端立即生效:  source ~/.zprofile"
echo "  2. 首次保存学号密码:  vpn save"
echo "  3. 连接校园网 VPN:   vpn on"
echo "  4. 查看状态 / 断开:  vpn status  |  vpn off"
