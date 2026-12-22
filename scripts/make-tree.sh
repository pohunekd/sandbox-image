#!/bin/bash
# Unpacks ubuntu-base into a new directory and installs a package list from the
# pinned archive snapshot, without root.
# usage: make-tree.sh <directory> <package list> [extra package...]
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

tree=$1 list=$2
shift 2
deb=$(deb_arch "$(host_arch)")
sha_var=UBUNTU_BASE_SHA256_$deb
tarball=$DL_DIR/ubuntu-base-$UBUNTU_BASE_VERSION-base-$deb.tar.gz
fetch "https://cdimage.ubuntu.com/ubuntu-base/releases/${UBUNTU_BASE_VERSION%.*}/release/${tarball##*/}" \
  "${!sha_var}" "$tarball"

mapfile -t packages < <(grep -v '^#' "$list")
packages+=("$@")

[ ! -e "$tree" ] || die "$tree already exists"
mkdir -p "$tree"
in_userns bash "$REPO_ROOT/scripts/make-tree-inner.sh" "$tree" "$tarball" \
  "https://snapshot.ubuntu.com/ubuntu/$UBUNTU_SNAPSHOT" "$UBUNTU_SUITE" "${packages[@]}"
