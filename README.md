# sandbox-image

The guest kernel and the root image for sandboxed
[Pohunek](https://github.com/zajca/pohunek) sessions. Neither an agent program nor a
Pohunek binary is part of the image.

- **Kernel:** Amazon Linux microVM kernel 6.18 with Firecracker's guest configuration,
  plus `CONFIG_NF_TABLES_IPV6` and `CONFIG_NFT_REDIR`. The guest has no KVM.
- **Root image:** Ubuntu 26.04 LTS as a read-only ext4 file with build tools, Python,
  Node, git and `curl` ([package list](config/rootfs-packages.txt)).
- **Architectures:** x86_64 and aarch64.

## Kernel source

Each release holds the exact source of its kernel as `linux-<version>.tar.zst`. It is the
commit named by `KERNEL_COMMIT` and `KERNEL_TAG` in [`config/pins.env`](config/pins.env),
from [amazonlinux/linux](https://github.com/amazonlinux/linux). The source of each Ubuntu
package is at [snapshot.ubuntu.com](https://snapshot.ubuntu.com), under the source name
and source version in the release's licence list.

Upstream signs its annotated tags, not its commits. Every build verifies the signature of
the pinned tag against [`config/kernel/signing-key.asc`](config/kernel/signing-key.asc),
fingerprint `07F76243BE07BA0BFA4DCFB6B89B767D44E8730F` (`AmazonLinuxKernel`). The key was
taken from `keyserver.ubuntu.com`; we found no publication by Amazon that confirms it,
and the tag signatures use SHA-1. The pinned commit id and source digest therefore
remain what a build relies on. The signing subkey expires on 2027-09-14: tags signed by
its successor are refused until `signing-key.asc` is updated by commit.

A new kernel always goes through a reviewed commit:

```sh
scripts/update-kernel-pins.sh "$WORK_DIR/pins.env"   # newest signed 6.18 tag
cp "$WORK_DIR/pins.env" config/pins.env              # then review and commit
```

## Build

The host needs `podman`, subordinate user and group ids (`/etc/subuid`,
`/etc/subgid`), `curl`, `git`, `gpg` and `python3`. Nothing runs under `sudo`: trees are
unpacked and built inside a user namespace.

```sh
export WORK_DIR=$PWD/work                    # downloads, build trees and results
BUILD_JOBS=8 scripts/build-kernel.sh x86_64  # or aarch64
scripts/build-rootfs.sh                      # for the host's architecture
scripts/boot-test.sh                         # needs /dev/kvm, mke2fs and flock
```

The results are in `$WORK_DIR/out`. The kernel can be cross compiled; the root image
has to be built on its own architecture.

## The boot test

The test starts Firecracker with the built kernel and image, two processors and 2 GiB,
talks to the guest over vsock and checks:

- the running kernel has every option in
  [`config/kernel/required.config`](config/kernel/required.config);
- the root file system is read-only and there is no `/dev/kvm`;
- an nftables rule redirects an IPv6 connection, which fails without the rule;
- Node, Rust, uv and Bun, at the versions in `pins.env`, start and run a program.

Where the user may not open `/dev/kvm`, `BOOT_IN_CONTAINER=1` runs Firecracker in a
container that gets the device and nothing else (needs `docker`).

**arm64 is booted by hand.** Hosted arm64 runners have no KVM, so CI builds and checks
the arm64 files without booting them. Before relying on them, run on an arm64 machine
with KVM:

```sh
export WORK_DIR=$PWD/work
BUILD_JOBS=8 scripts/build-kernel.sh aarch64 && scripts/build-rootfs.sh && scripts/boot-test.sh
```

To boot downloaded release files instead, unpack the image with `zstd -d` and set
`KERNEL`, `ROOTFS` and `KERNEL_RELEASE` (a file that holds the manifest's
`kernel_version`) for `scripts/boot-test.sh`.

## Releases

[`release.yml`](.github/workflows/release.yml) runs monthly and on demand. It moves the
Ubuntu snapshot time to today, builds with the committed kernel pins, tests, attests and
publishes, and warns when a newer kernel tag is waiting. It publishes only when the repository variable `RELEASES_ENABLED` is
`true`. GitHub disables scheduled workflows of a public repository after 60 days without
activity in it.

## Verify a release

```sh
gh release download <tag> --repo pohunekd/sandbox-image
sha256sum -c SHA256SUMS
gh attestation verify manifest.json --repo pohunekd/sandbox-image
```

Run `gh attestation verify` for each file you use.

## Reproducibility

The same commit with the same `pins.env` is meant to give the same kernel and the same
root image, byte for byte: both come out of a builder tree installed from the pinned
snapshot, at fixed paths and with fixed times. On x86_64, a hosted runner and another
machine produced identical files. A kernel cross compiled on x86_64 is not the one built on arm64, because the
compilers differ. A monthly release is built with its own `pins.env`, so put that file
in place (`PINS_FILE=/path/to/pins.env`) to rebuild it.

To compare, build twice into two directories and run `cmp` on the files in `out/`.

## Licence

The scripts of this repository are under the [MIT licence](LICENSE). The kernel is under
GPL-2.0 and each package of the image under its own licences, listed with every release.
