# shellcheck shell=bash
# Shared setup of the build scripts. Source it; do not run it.
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PINS_FILE=${PINS_FILE:-$REPO_ROOT/config/pins.env}
# shellcheck source=scripts/pins.sh
source "$REPO_ROOT/scripts/pins.sh"
load_pins "$PINS_FILE"
# shellcheck source=config/build.env
source "$REPO_ROOT/config/build.env"

die() {
  echo "error: $*" >&2
  exit 1
}

: "${WORK_DIR:?set WORK_DIR to a directory for downloads, build trees and results}"
mkdir -p "$WORK_DIR"
WORK_DIR=$(cd "$WORK_DIR" && pwd)
DL_DIR=$WORK_DIR/dl
OUT_DIR=$WORK_DIR/out
mkdir -p "$DL_DIR" "$OUT_DIR"

host_arch() {
  case $(uname -m) in
    x86_64) echo x86_64 ;;
    aarch64 | arm64) echo aarch64 ;;
    *) die "unsupported host architecture $(uname -m)" ;;
  esac
}

deb_arch() {
  case $1 in
    x86_64) echo amd64 ;;
    aarch64) echo arm64 ;;
    *) die "unknown architecture '$1' (x86_64 or aarch64)" ;;
  esac
}

# The time written into the produced files.
snapshot_epoch() {
  local s=$UBUNTU_SNAPSHOT
  date -u -d "${s:0:4}-${s:4:2}-${s:6:2} ${s:9:2}:${s:11:2}:${s:13:2}" +%s
}

sha_ok() { # <file> <sha256>
  [ -f "$1" ] && echo "$2  $1" | sha256sum -c --status -
}

fetch() { # <url> <sha256> <file>
  sha_ok "$3" "$2" && return 0
  curl -sSfL --retry 3 -o "$3.part" "$1"
  sha_ok "$3.part" "$2" || die "SHA-256 mismatch: $1"
  mv "$3.part" "$3"
}

# Runs a command as root of a user namespace with the caller's subordinate ids,
# in its own mount and PID namespace. `podman unshare` is used because Ubuntu's
# AppArmor policy lets podman, and not a bare `unshare`, create user namespaces.
in_userns() {
  podman unshare unshare --mount --pid --fork --kill-child -- "$@"
}
