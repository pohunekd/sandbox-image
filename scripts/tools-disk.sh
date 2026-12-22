#!/bin/bash
# Fetches the pinned tools of the start check into a directory tree.
# usage: tools-disk.sh <directory>
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

tree=$1
arch=$(host_arch)
case $arch in
  x86_64) node_arch=x64 bun_arch=x64 ;;
  aarch64) node_arch=arm64 bun_arch=aarch64 ;;
esac
pin() { local name=$1_SHA256_$arch; echo "${!name}"; }

triple=$arch-unknown-linux-gnu
node=node-v$NODE_VERSION-linux-$node_arch
rust=rust-$RUST_VERSION-$triple
uv=uv-$triple
python=cpython-$PYTHON_VERSION+$PYTHON_BUILD_STANDALONE_RELEASE-$triple-install_only
bun=bun-linux-$bun_arch

fetch "https://nodejs.org/dist/v$NODE_VERSION/$node.tar.xz" "$(pin NODE)" "$DL_DIR/$node.tar.xz"
fetch "https://static.rust-lang.org/dist/$rust.tar.xz" "$(pin RUST)" "$DL_DIR/$rust.tar.xz"
fetch "https://github.com/astral-sh/uv/releases/download/$UV_VERSION/$uv.tar.gz" \
  "$(pin UV)" "$DL_DIR/$uv-$UV_VERSION.tar.gz"
fetch "https://github.com/astral-sh/python-build-standalone/releases/download/$PYTHON_BUILD_STANDALONE_RELEASE/$python.tar.gz" \
  "$(pin PYTHON)" "$DL_DIR/$python.tar.gz"
fetch "https://github.com/oven-sh/bun/releases/download/bun-v$BUN_VERSION/$bun.zip" \
  "$(pin BUN)" "$DL_DIR/$bun-$BUN_VERSION.zip"

rm -rf "$tree"
mkdir -p "$tree"/{node,rust,uv,python,bun,.unpack}
tar -C "$tree/node" --strip-components=1 -xf "$DL_DIR/$node.tar.xz"
# The Rust archive holds one directory per component, each a piece of the prefix.
tar -C "$tree/.unpack" --strip-components=1 -xf "$DL_DIR/$rust.tar.xz"
for component in rustc cargo "rust-std-$triple"; do
  cp -a "$tree/.unpack/$component/." "$tree/rust/"
done
tar -C "$tree/uv" --strip-components=1 -xf "$DL_DIR/$uv-$UV_VERSION.tar.gz"
tar -C "$tree/python" --strip-components=1 -xf "$DL_DIR/$python.tar.gz"
python3 -I -m zipfile -e "$DL_DIR/$bun-$BUN_VERSION.zip" "$tree/.unpack"
cp "$tree/.unpack/$bun/bun" "$tree/bun/bun"
chmod 755 "$tree/bun/bun"
rm -rf "$tree/.unpack"
