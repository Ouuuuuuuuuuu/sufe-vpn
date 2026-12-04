#!/bin/bash
set -euo pipefail

# Package a self-contained, relocatable macOS arm64 release tarball
# Usage: ./scripts/package-release.sh

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_PREFIX="$ROOT_DIR/build/prefix"
STAGE_NAME="sufe-vpn-macos-arm64"
STAGE_DIR="$ROOT_DIR/build/$STAGE_NAME"
DIST_DIR="$ROOT_DIR/dist"

# Sanitize environment
unset CONDA_PREFIX CONDA_DEFAULT_ENV CONDA_PYTHON_EXE CONDA_SHLVL
unset DYLD_LIBRARY_PATH DYLD_FALLBACK_LIBRARY_PATH LD_LIBRARY_PATH
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

if [ "${SKIP_BUILD:-0}" != "1" ] || [ ! -x "$BUILD_PREFIX/sbin/openconnect" ]; then
  "$ROOT_DIR/scripts/build-openconnect.sh" "$BUILD_PREFIX"
fi

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/bin" "$STAGE_DIR/lib" "$DIST_DIR"

cp "$BUILD_PREFIX/sbin/openconnect" "$STAGE_DIR/bin/openconnect"
cp "$BUILD_PREFIX/etc/vpnc/vpnc-script" "$STAGE_DIR/vpnc-script"
cp "$ROOT_DIR/bin/vpn" "$STAGE_DIR/bin/vpn"
cp "$ROOT_DIR/LICENSE" "$STAGE_DIR/LICENSE"
cp "$ROOT_DIR/THIRD_PARTY_NOTICES.md" "$STAGE_DIR/THIRD_PARTY_NOTICES.md"

chmod 755 "$STAGE_DIR/bin/openconnect" "$STAGE_DIR/bin/vpn" "$STAGE_DIR/vpnc-script"

echo "==> Collecting and relinking non-system dylibs ..."
python3 - "$STAGE_DIR/bin/openconnect" "$STAGE_DIR/lib" "$BUILD_PREFIX/lib" <<'PYEOF'
import os
import shutil
import subprocess
import sys

openconnect_bin = os.path.abspath(sys.argv[1])
lib_dir = os.path.abspath(sys.argv[2])
build_lib = os.path.abspath(sys.argv[3])

SEARCH_DIRS = [build_lib, "/opt/homebrew/lib"]

def is_system_dep(dep: str) -> bool:
    return dep.startswith("/usr/lib/") or dep.startswith("/System/")

def list_deps(path: str):
    out = subprocess.check_output(["otool", "-L", path], text=True)
    deps = []
    for line in out.splitlines()[1:]:
        dep = line.strip().split(" ")[0]
        if dep and not is_system_dep(dep):
            deps.append(dep)
    return deps

def list_rpaths(path: str):
    out = subprocess.check_output(["otool", "-l", path], text=True)
    lines = out.splitlines()
    rpaths = []
    for i, line in enumerate(lines):
        if line.strip() == "cmd LC_RPATH":
            for j in range(i + 1, min(i + 5, len(lines))):
                s = lines[j].strip()
                if s.startswith("path "):
                    rpaths.append(s.split(" ")[1])
                    break
    return rpaths

def resolve_dep(dep: str, parent_rpaths):
    if dep.startswith("@rpath/"):
        name = dep[len("@rpath/"):]
        for r in list(parent_rpaths) + SEARCH_DIRS:
            cand = os.path.join(r, name)
            if os.path.exists(cand):
                return os.path.realpath(cand)
        raise RuntimeError(f"Cannot resolve {dep} (rpaths={parent_rpaths})")
    if dep.startswith("@loader_path/"):
        raise RuntimeError(f"Unexpected @loader_path in source binary: {dep}")
    if os.path.exists(dep):
        return os.path.realpath(dep)
    raise RuntimeError(f"Missing dependency: {dep}")

# Map desired bundled basename -> real source path
collected = {}
queue = [(openconnect_bin, True)]
visited_src = set()

while queue:
    cur_path, is_exe = queue.pop(0)
    rpaths = list_rpaths(cur_path)
    deps = list_deps(cur_path)
    # Skip self-id on dylibs (first entry of otool -L)
    if not is_exe and deps:
        deps = deps[1:]
    for dep in deps:
        base = os.path.basename(dep)
        real_src = resolve_dep(dep, rpaths)
        if base not in collected:
            collected[base] = real_src
        if real_src not in visited_src:
            visited_src.add(real_src)
            queue.append((real_src, False))

for base, real_src in sorted(collected.items()):
    dst = os.path.join(lib_dir, base)
    shutil.copy2(real_src, dst)
    os.chmod(dst, 0o755)
    print(f"  bundled {base} <- {real_src}")

# Rewrite Mach-O load commands on openconnect binary
for r in list_rpaths(openconnect_bin):
    subprocess.check_call(["install_name_tool", "-delete_rpath", r, openconnect_bin])
subprocess.check_call(["install_name_tool", "-add_rpath", "@executable_path/../lib", openconnect_bin])
for dep in list_deps(openconnect_bin):
    base = os.path.basename(dep)
    subprocess.check_call(["install_name_tool", "-change", dep, f"@executable_path/../lib/{base}", openconnect_bin])

# Rewrite Mach-O load commands on each bundled dylib
for base in sorted(collected.keys()):
    dst = os.path.join(lib_dir, base)
    for r in list_rpaths(dst):
        subprocess.check_call(["install_name_tool", "-delete_rpath", r, dst])
    subprocess.check_call(["install_name_tool", "-id", f"@loader_path/{base}", dst])
    deps = list_deps(dst)
    for dep in deps[1:]:
        dep_base = os.path.basename(dep)
        subprocess.check_call(["install_name_tool", "-change", dep, f"@loader_path/{dep_base}", dst])
PYEOF

echo "==> Ad-hoc signing binaries ..."
for f in "$STAGE_DIR"/lib/*.dylib "$STAGE_DIR/bin/openconnect"; do
  codesign --force --sign - "$f"
done

echo "==> Verifying zero external library references ..."
for f in "$STAGE_DIR/bin/openconnect" "$STAGE_DIR"/lib/*.dylib; do
  if otool -L "$f" | tail -n +2 | grep -E '/Users/|/opt/homebrew/|/opt/anaconda3/|/usr/local/' >/dev/null; then
    echo "Error: external library reference still present in $f:" >&2
    otool -L "$f" >&2
    exit 1
  fi
done

if strings "$STAGE_DIR/bin/openconnect" | grep -E '/Users/|/opt/anaconda3/' >/dev/null; then
  echo "Error: build-host path string still present in openconnect binary:" >&2
  strings "$STAGE_DIR/bin/openconnect" | grep -E '/Users/|/opt/anaconda3/' >&2
  exit 1
fi

echo "==> Verifying relocated binary in clean environment ..."
VERSION_OUT="$(env -i PATH=/usr/bin:/bin "$STAGE_DIR/bin/openconnect" --version)"
echo "$VERSION_OUT" | head -n 4
echo "$VERSION_OUT" | grep -q "array" || { echo "Error: array protocol missing!" >&2; exit 1; }

TARBALL_PATH="$DIST_DIR/$STAGE_NAME.tar.gz"
tar -C "$ROOT_DIR/build" -czf "$TARBALL_PATH" "$STAGE_NAME"
(
  cd "$DIST_DIR"
  shasum -a 256 "$STAGE_NAME.tar.gz" > "$STAGE_NAME.tar.gz.sha256"
)

echo "✔ Release archive created: $TARBALL_PATH"
ls -lh "$TARBALL_PATH" "$TARBALL_PATH.sha256"
