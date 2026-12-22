#!/bin/bash
# Fetches the pinned kernel commit and writes its source archive, checked against
# the pinned SHA-256.
# usage: fetch-kernel.sh
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

archive=$DL_DIR/linux-$KERNEL_COMMIT.tar
sha_ok "$archive" "$KERNEL_SOURCE_SHA256" && exit 0

git_dir=$WORK_DIR/kernel.git
[ -d "$git_dir" ] || git init -q --bare "$git_dir"
git -C "$git_dir" fetch -q --depth 1 --no-tags "$KERNEL_REPOSITORY" "$KERNEL_COMMIT"
git -C "$git_dir" archive --format=tar -o "$archive.part" "$KERNEL_COMMIT"
sha_ok "$archive.part" "$KERNEL_SOURCE_SHA256" ||
  die "kernel source SHA-256 is $(sha256sum "$archive.part" | cut -d' ' -f1), pinned $KERNEL_SOURCE_SHA256"
mv "$archive.part" "$archive"
