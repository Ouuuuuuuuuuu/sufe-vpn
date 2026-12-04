#!/bin/bash
set -euo pipefail

# Clean Apple Silicon (arm64) build script for patched OpenConnect 9.21
# Usage: ./scripts/build-openconnect.sh [PREFIX]

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${1:-$ROOT_DIR/build/prefix}"
BUILD_DIR="${SUFE_VPN_BUILD_DIR:-$ROOT_DIR/build/src}"
TARBALL_URL="https://www.infradead.org/openconnect/download/openconnect-9.21.tar.gz"
TARBALL_SHA256="5b32369467db6e5f317aa1ed12cfcbb81ed00bdbc765450b6bfcbdc300944a58"
VPNC_SCRIPT_URL="https://gitlab.com/openconnect/vpnc-scripts/-/raw/master/vpnc-script"

# Sanitize environment so Anaconda / custom user libraries never leak into the build
unset CONDA_PREFIX CONDA_DEFAULT_ENV CONDA_PYTHON_EXE CONDA_SHLVL
unset DYLD_LIBRARY_PATH DYLD_FALLBACK_LIBRARY_PATH LD_LIBRARY_PATH
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

if [ "$(uname -s)" != "Darwin" ] || [ "$(uname -m)" != "arm64" ]; then
  echo "Error: this build script targets macOS Apple Silicon (arm64)." >&2
  exit 1
fi

command -v pkg-config >/dev/null 2>&1 || { echo "Error: pkg-config not found (brew install pkg-config)" >&2; exit 1; }
command -v make >/dev/null 2>&1 || { echo "Error: make not found (xcode-select --install)" >&2; exit 1; }

PKG_PATHS="/opt/homebrew/lib/pkgconfig"
for formula in gnutls nettle gmp p11-kit libtasn1 libidn2 libunistring gettext; do
  if [ -d "/opt/homebrew/opt/$formula/lib/pkgconfig" ]; then
    PKG_PATHS="$PKG_PATHS:/opt/homebrew/opt/$formula/lib/pkgconfig"
  fi
done
export PKG_CONFIG_PATH="$PKG_PATHS"

mkdir -p "$BUILD_DIR" "$PREFIX"

TARBALL="${OPENCONNECT_TARBALL:-$BUILD_DIR/openconnect-9.21.tar.gz}"
if [ ! -f "$TARBALL" ]; then
  echo "==> Downloading OpenConnect 9.21 ..."
  curl -fsSL -o "$TARBALL" "$TARBALL_URL"
fi

echo "==> Verifying tarball SHA-256 ..."
echo "$TARBALL_SHA256  $TARBALL" | shasum -a 256 -c -

SRC_DIR="$BUILD_DIR/openconnect-9.21"
rm -rf "$SRC_DIR"
tar -xzf "$TARBALL" -C "$BUILD_DIR"

echo "==> Applying SUFE Array large JSON patch ..."
patch -d "$SRC_DIR" -p1 < "$ROOT_DIR/patches/openconnect-9.21-array-large-json.patch"

VPNC_TARGET="$PREFIX/etc/vpnc/vpnc-script"
mkdir -p "$(dirname "$VPNC_TARGET")"
if [ -f "/opt/homebrew/etc/vpnc/vpnc-script" ]; then
  cp "/opt/homebrew/etc/vpnc/vpnc-script" "$VPNC_TARGET"
else
  echo "==> Downloading vpnc-script ..."
  curl -fsSL -o "$VPNC_TARGET" "$VPNC_SCRIPT_URL"
fi
head -n 1 "$VPNC_TARGET" | grep -q '^#!/bin/sh' || { echo "Error: invalid vpnc-script" >&2; exit 1; }
chmod +x "$VPNC_TARGET"

echo "==> Configuring OpenConnect 9.21 ..."
cd "$SRC_DIR"
./configure \
  --prefix="$PREFIX" \
  --with-vpnc-script="/etc/vpnc/vpnc-script" \
  --with-gnutls \
  --without-stoken \
  --without-libpcsclite \
  --without-libpskc \
  --without-gssapi \
  --without-lz4 \
  --without-libproxy \
  --disable-nls

echo "==> Building OpenConnect 9.21 ..."
make -j"$(sysctl -n hw.ncpu)"
make install

echo "✔ Built OpenConnect at: $PREFIX/sbin/openconnect"
