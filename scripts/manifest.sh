#!/bin/bash
# Collects the release files of both architectures from a build output directory,
# and writes manifest.json and SHA256SUMS over them.
# usage: manifest.sh <build output directory> <release directory>
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

from=$1 to=$2
[ ! -e "$to" ] || die "$to already exists"
mkdir -p "$to"
entries=$(mktemp)
trap 'rm -f "$entries"' EXIT

sha_of() { sha256sum "$1" | cut -d' ' -f1; }

add() { # <file> <kind> <arch> <kernel version> [<extra JSON object>]
  local path=$to/$1
  jq -cn --arg file "$1" --arg kind "$2" --arg arch "$3" --arg sha256 "$(sha_of "$path")" \
    --argjson size "$(stat -c %s "$path")" --arg kernel_version "$4" \
    --arg ubuntu_snapshot "$UBUNTU_SNAPSHOT" --argjson extra "${5:-{\}}" \
    '{file: $file, kind: $kind, arch: $arch, size: $size, sha256: $sha256,
      kernel_version: $kernel_version, ubuntu_snapshot: $ubuntu_snapshot} + $extra' >>"$entries"
}

take() { # <file>
  [ -s "$from/$1" ] || die "the build output has no $1"
  cp "$from/$1" "$to/$1"
}

for arch in x86_64 aarch64; do
  [ -s "$from/kernel-release-$arch" ] || die "the build output has no kernel-release-$arch"
  version=$(cat "$from/kernel-release-$arch")
  # It becomes part of a file name.
  [[ $version =~ ^6\.18\.[0-9]+$ ]] || die "unexpected kernel release in kernel-release-$arch"
  for spec in "kernel-$arch kernel" "kernel-config-$arch kernel-config" \
    "packages-$arch.tsv packages" "licences-$arch.tar.gz licences"; do
    read -r file kind <<<"$spec"
    take "$file"
    add "$file" "$kind" "$arch" "$version"
  done
  take "rootfs-$arch.ext4.zst"
  [ -s "$from/rootfs-$arch.unpacked" ] || die "the build output has no rootfs-$arch.unpacked"
  read -r size sha <"$from/rootfs-$arch.unpacked"
  add "rootfs-$arch.ext4.zst" rootfs "$arch" "$version" \
    "$(jq -cn --arg file "rootfs-$arch.ext4" --argjson size "$size" --arg sha256 "$sha" \
      '{unpacked: {file: $file, size: $size, sha256: $sha256}}')"
done
# The exact source of the released kernel travels with it.
[ "$(cat "$from/kernel-release-x86_64")" = "$(cat "$from/kernel-release-aarch64")" ] ||
  die "the two architectures were built from different kernels"
"$REPO_ROOT/scripts/fetch-kernel.sh"
source_tar=$DL_DIR/linux-$KERNEL_COMMIT.tar
zstd -q -T1 "-$KERNEL_SOURCE_ZSTD_LEVEL" "$source_tar" -o "$to/linux-$version.tar.zst"
add "linux-$version.tar.zst" kernel-source any "$version" \
  "$(jq -cn --arg file "linux-$version.tar" --argjson size "$(stat -c %s "$source_tar")" \
    --arg sha256 "$KERNEL_SOURCE_SHA256" '{unpacked: {file: $file, size: $size, sha256: $sha256}}')"

cp "$PINS_FILE" "$to/pins.env"
add pins.env pins any "$version"

jq -s '{schema: 1, files: .}' "$entries" >"$to/manifest.json"
(cd "$to" && sha256sum -- * >../SHA256SUMS.tmp && mv ../SHA256SUMS.tmp SHA256SUMS)
