#!/bin/bash
# Fetches the pinned kernel tag, checks its signature and commit, and writes the
# source archive, checked against the pinned SHA-256.
# usage: fetch-kernel.sh
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"
# shellcheck source=scripts/kernel-tag.sh
source "$REPO_ROOT/scripts/kernel-tag.sh"

# Kernel and root image builds may start at the same time.
exec 7>"$WORK_DIR/kernel.lock"
flock 7

commit=$(signed_tag_commit "$KERNEL_TAG")
[ "$commit" = "$KERNEL_COMMIT" ] || die "tag $KERNEL_TAG names commit $commit, pinned $KERNEL_COMMIT"

archive=$DL_DIR/linux-$KERNEL_COMMIT.tar
sha_ok "$archive" "$KERNEL_SOURCE_SHA256" && exit 0
git -C "$KERNEL_GIT_DIR" archive --format=tar -o "$archive.part" "$KERNEL_COMMIT"
sha_ok "$archive.part" "$KERNEL_SOURCE_SHA256" ||
  die "kernel source SHA-256 is $(sha256sum "$archive.part" | cut -d' ' -f1), pinned $KERNEL_SOURCE_SHA256"
mv "$archive.part" "$archive"
