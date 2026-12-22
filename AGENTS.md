# Instructions for agents

Build scripts for the guest kernel and root image; see [README.md](README.md). The
repository is public: no host names, user names, local paths or internal ids.

## Build and test

```sh
export WORK_DIR=<directory on a disk with 15 GiB free, outside git>
BUILD_JOBS=8 scripts/build-kernel.sh x86_64   # includes the option check
BUILD_JOBS=8 scripts/build-kernel.sh aarch64  # cross compiled on x86_64
scripts/build-rootfs.sh
scripts/boot-test.sh                          # one VM at a time, needs /dev/kvm
```

Shell scripts pass shellcheck: `shellcheck -x scripts/*.sh test/boot/tools.sh`.

To see the boot test fail, pass a kernel without one of the required options as
`KERNEL` (with its `KERNEL_RELEASE`).

## Rules

- Every input is pinned by version and SHA-256 in `config/pins.env`, the packages by the
  Ubuntu snapshot time. GitHub actions are pinned by commit.
- No `sudo` and no privileged container, locally or in CI.
- Only the release job may have write permissions.
- Release file names and the manifest format are read by Pohunek; `scripts/manifest.sh`
  defines them. Raise `schema` when a field changes meaning.
- Tests are the option check, the boot test and the tool start check.
