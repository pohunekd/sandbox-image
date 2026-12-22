Guest kernel and root image for sandboxed Pohunek sessions.

- `manifest.json` lists every file with its size and SHA-256; `SHA256SUMS` repeats the digests.
- `linux-<version>.tar.zst` is the exact source of the kernel.
- `pins.env` holds the exact inputs of this release, among them the kernel tag and
  commit and the Ubuntu snapshot time.
- Verify a file: `gh attestation verify <file> --repo pohunekd/sandbox-image`
- The x86_64 files passed the boot test under Firecracker. The arm64 files are built
  and checked but **not booted** by CI, which has no KVM on arm64.
