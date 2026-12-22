#!/bin/bash
# Makes the builder tree of the host's architecture, once per set of pins and
# packages, and prints its path.
# usage: builder.sh [extra package...]
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

key=$({
  echo "$(host_arch) $UBUNTU_SNAPSHOT $UBUNTU_BASE_VERSION $*"
  cat "$REPO_ROOT/config/builder-packages.txt" "$REPO_ROOT"/scripts/make-tree*.sh
} | sha256sum | cut -c1-12)
tree=$WORK_DIR/builder-$key
# Kernel and root image builds may start at the same time.
exec 8>"$tree.lock"
flock 8
if [ ! -e "$tree.ok" ]; then
  [ ! -e "$tree" ] || in_userns rm -rf "$tree"
  "$REPO_ROOT/scripts/make-tree.sh" "$tree" "$REPO_ROOT/config/builder-packages.txt" "$@" >&2
  : >"$tree.ok"
fi
echo "$tree"
