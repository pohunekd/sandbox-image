#!/bin/bash
# Builds the guest root image of the host's architecture, with its package and
# licence lists.
# usage: build-rootfs.sh
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

arch=$(host_arch)
tree=$WORK_DIR/rootfs-tree-$arch
build=$WORK_DIR/rootfs-$arch

[ ! -e "$tree" ] || in_userns rm -rf "$tree"
"$REPO_ROOT/scripts/make-tree.sh" "$tree" "$REPO_ROOT/config/rootfs-packages.txt"
builder=$("$REPO_ROOT/scripts/builder.sh")

[ ! -e "$build" ] || in_userns rm -rf "$build"
mkdir -p "$build"
# The licence list of a release covers the kernel as well.
"$REPO_ROOT/scripts/fetch-kernel.sh"
mkdir "$build/kernel-licences"
tar -C "$build/kernel-licences" -xf "$DL_DIR/linux-$KERNEL_COMMIT.tar" COPYING LICENSES

in_userns "$REPO_ROOT/scripts/chroot-run.sh" "$builder" \
  "$tree:/mnt/root" "$build:/build" "$REPO_ROOT/scripts:/scripts" -- \
  bash /scripts/rootfs-image.sh "$(snapshot_epoch)" "$ROOTFS_SIZE_MIB" "$ROOTFS_UUID" \
  "$ROOTFS_ZSTD_LEVEL" "$KERNEL_REPOSITORY" "$KERNEL_TAG" "$KERNEL_COMMIT"

mv "$build/rootfs.ext4" "$OUT_DIR/rootfs-$arch.ext4"
echo "$(stat -c %s "$OUT_DIR/rootfs-$arch.ext4") $(sha256sum "$OUT_DIR/rootfs-$arch.ext4" | cut -d' ' -f1)" \
  >"$OUT_DIR/rootfs-$arch.unpacked"
cp "$build/rootfs.ext4.zst" "$OUT_DIR/rootfs-$arch.ext4.zst"
cp "$build/packages.tsv" "$OUT_DIR/packages-$arch.tsv"
cp "$build/licences.tar.gz" "$OUT_DIR/licences-$arch.tar.gz"
in_userns rm -rf "$tree"
sha256sum "$OUT_DIR/rootfs-$arch.ext4" "$OUT_DIR/rootfs-$arch.ext4.zst"
