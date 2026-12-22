#!/bin/bash
# Builds the guest kernel inside the builder tree. BUILD_JOBS sets the number of
# compile jobs. An architecture other than the host's is cross compiled.
# usage: build-kernel.sh <x86_64|aarch64>
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

arch=$1
: "${BUILD_JOBS:?set BUILD_JOBS to the number of compile jobs}"
deb_arch "$arch" >/dev/null

case $arch in
  x86_64) karch=x86 target=vmlinux image=vmlinux cross=x86_64-linux-gnu- cross_package=gcc-x86-64-linux-gnu ;;
  aarch64) karch=arm64 target=Image image=arch/arm64/boot/Image cross=aarch64-linux-gnu- cross_package=gcc-aarch64-linux-gnu ;;
esac
extra=()
if [ "$arch" = "$(host_arch)" ]; then
  cross=
else
  extra+=("$cross_package")
fi

fc_config=$DL_DIR/microvm-kernel-ci-$arch-6.18.config
ci_config=$DL_DIR/ci.config
fc_base=https://raw.githubusercontent.com/firecracker-microvm/firecracker/v$FIRECRACKER_VERSION/resources/guest_configs
sha_var=FIRECRACKER_CONFIG_SHA256_$arch
fetch "$fc_base/${fc_config##*/}" "${!sha_var}" "$fc_config"
# shellcheck disable=SC2154 # set by load_pins
fetch "$fc_base/ci.config" "$FIRECRACKER_CONFIG_SHA256_ci" "$ci_config"

"$REPO_ROOT/scripts/fetch-kernel.sh"
builder=$("$REPO_ROOT/scripts/builder.sh" "${extra[@]}")

# Source and output sit at fixed paths inside the builder tree, so the paths
# compiled into the kernel are the same on every machine.
build=$WORK_DIR/kernel-$arch
rm -rf "$build"
mkdir -p "$build/src" "$build/obj"
tar -C "$build/src" -xf "$DL_DIR/linux-$KERNEL_COMMIT.tar"
cat "$fc_config" "$ci_config" "$REPO_ROOT/config/kernel/guest.fragment" >"$build/obj/.config"

# The committer time of the pinned commit, which `git archive` gives every file.
epoch=$(stat -c %Y "$build/src/Makefile")

# shellcheck disable=SC2016 # expanded by the shell inside the tree
in_userns "$REPO_ROOT/scripts/chroot-run.sh" "$builder" "$build:/build" -- /bin/sh -ec '
  export KBUILD_BUILD_TIMESTAMP="$(date -u -d "@$1")" KBUILD_BUILD_USER="$2" KBUILD_BUILD_HOST="$3"
  export KBUILD_BUILD_VERSION=1
  make -C /build/src O=/build/obj ARCH="$4" CROSS_COMPILE="$5" LOCALVERSION= olddefconfig >/build/config.log
  make -C /build/src O=/build/obj ARCH="$4" CROSS_COMPILE="$5" LOCALVERSION= -j"$6" "$7" >/build/make.log 2>&1 ||
    { grep -nE "error|Error" /build/make.log | head -30; exit 1; }
  make -s -C /build/src O=/build/obj ARCH="$4" CROSS_COMPILE="$5" LOCALVERSION= kernelrelease >/build/release
  if [ "$7" = vmlinux ]; then
    "${5}objcopy" --strip-debug /build/obj/vmlinux /build/kernel
  else
    cp /build/obj/arch/arm64/boot/Image /build/kernel
  fi
' sh "$epoch" "$KERNEL_BUILD_USER" "$KERNEL_BUILD_HOST" "$karch" "$cross" "$BUILD_JOBS" "$target"

"$REPO_ROOT/scripts/check-kernel-config.sh" "$build/obj/.config" "$REPO_ROOT/config/kernel/required.config"
[ -s "$build/obj/$image" ] || die "the build produced no $image"

cp "$build/kernel" "$OUT_DIR/kernel-$arch"
cp "$build/obj/.config" "$OUT_DIR/kernel-config-$arch"
cp "$build/release" "$OUT_DIR/kernel-release-$arch"
# The trees take gigabytes that a CI runner needs for the root image. The logs stay.
rm -rf "$build/src" "$build/obj"
echo "built kernel-$arch $(cat "$build/release")"
sha256sum "$OUT_DIR/kernel-$arch" "$OUT_DIR/kernel-config-$arch"
