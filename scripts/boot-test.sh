#!/bin/bash
# Boots the built kernel and root image of the host's architecture under
# Firecracker and checks the guest. Needs access to /dev/kvm.
#
# KERNEL, KERNEL_RELEASE, ROOTFS and REQUIRED_CONFIG replace the defaults.
# BOOT_IN_CONTAINER=1 runs Firecracker in a container that is given /dev/kvm and
# nothing else, for hosts where the user may not open the device.
# usage: boot-test.sh
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"
# shellcheck source=config/boot-test.env
source "$REPO_ROOT/config/boot-test.env"

arch=$(host_arch)
KERNEL=${KERNEL:-$OUT_DIR/kernel-$arch}
KERNEL_RELEASE=${KERNEL_RELEASE:-$OUT_DIR/kernel-release-$arch}
ROOTFS=${ROOTFS:-$OUT_DIR/rootfs-$arch.ext4}
REQUIRED_CONFIG=${REQUIRED_CONFIG:-$REPO_ROOT/config/kernel/required.config}

# One test machine at a time.
exec 9>"$WORK_DIR/boot-test.lock"
flock 9

run=$WORK_DIR/boot-$arch
rm -rf "$run"
mkdir -p "$run/firecracker-release"

release=firecracker-v$FIRECRACKER_VERSION-$arch
sha_var=FIRECRACKER_SHA256_$arch
fetch "https://github.com/firecracker-microvm/firecracker/releases/download/v$FIRECRACKER_VERSION/$release.tgz" \
  "${!sha_var}" "$DL_DIR/$release.tgz"
tar -C "$run/firecracker-release" -xzf "$DL_DIR/$release.tgz"
cp "$run/firecracker-release/release-v$FIRECRACKER_VERSION-$arch/$release" "$run/firecracker"

cp --reflink=auto "$KERNEL" "$run/kernel"
cp --reflink=auto "$KERNEL_RELEASE" "$run/kernel-release"
cp --reflink=auto "$ROOTFS" "$run/rootfs.ext4"
cp "$REQUIRED_CONFIG" "$run/required.config"
cp "$REPO_ROOT/scripts/check-kernel-config.sh" "$REPO_ROOT/test/boot/run.py" "$run/"

tree=$run/test-tree
"$REPO_ROOT/scripts/tools-disk.sh" "$tree/tools"
cp "$REPO_ROOT"/test/boot/{agent.py,nft_ipv6.py,tools.sh} "$tree/"
size=$(($(du -sm "$tree" | cut -f1) * 5 / 4 + 64))
PATH=$PATH:/usr/sbin:/sbin mke2fs -q -t ext4 -O '^has_journal' -m 0 -d "$tree" "$run/test.ext4" "${size}M"
rm -rf "$tree"

settings=(BOOT_VCPUS BOOT_MEM_MIB BOOT_VSOCK_PORT BOOT_TIMEOUT_S BOOT_COMMAND_TIMEOUT_S)
export "${settings[@]}"
if [ "${BOOT_IN_CONTAINER:-}" = 1 ]; then
  options=()
  for name in "${settings[@]}"; do options+=(--env "$name"); done
  # The process in the container is the caller, plus the group that owns /dev/kvm.
  docker run --rm --device /dev/kvm --network none --cap-drop ALL --security-opt no-new-privileges \
    --user "$(id -u):$(id -g)" --group-add "$(stat -c %g /dev/kvm)" \
    --volume "$run:/run-dir" "${options[@]}" "$BOOT_CONTAINER_IMAGE" python3 -I /run-dir/run.py /run-dir
else
  python3 -I "$run/run.py" "$run"
fi
