#!/bin/bash
# What the pin handling has to refuse, against a local stand-in for the upstream
# kernel repository. Needs git and gpg, no network.
# usage: pins-test.sh   (WORK_DIR as for the build scripts)
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
: "${WORK_DIR:?set WORK_DIR}"
mkdir -p "$WORK_DIR"
tmp=$(mktemp -d "$(cd "$WORK_DIR" && pwd)/pins-test.XXXXXX")
export GNUPGHOME=$tmp/gnupg
trap 'gpgconf --kill all; rm -rf "$tmp"' EXIT
mkdir -m 700 "$GNUPGHOME"
echo no-auto-check-trustdb >"$GNUPGHOME/gpg.conf"
# The caller's git settings must not change how tags are made and verified.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS

# A throwaway signing key, which takes the place of the pinned one.
gpg --batch --quiet --passphrase '' --quick-generate-key 'pins test <test@example.invalid>' \
  ed25519 sign never 2>/dev/null
fingerprint=$(gpg --batch --with-colons --list-keys | awk -F: '$1 == "fpr" { print $10; exit }')
gpg --batch --armor --export "$fingerprint" >"$tmp/key.asc"

upstream=$tmp/upstream
git init -q "$upstream"
git_upstream() {
  git -C "$upstream" -c user.name=test -c user.email=test@example.invalid \
    -c user.signingkey="$fingerprint" "$@"
}
git_upstream commit -q --allow-empty -m kernel

pinned=kernel6.18-6.18.65-1.1.amzn2023
sed -e "s|^KERNEL_TAG=.*|KERNEL_TAG=$pinned|" \
  -e "s|^KERNEL_SIGNING_KEY=.*|KERNEL_SIGNING_KEY=$fingerprint|" \
  "$repo/config/pins.env" >"$tmp/pins.env"

# git reads the pinned https address from the local stand-in.
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.$upstream.insteadOf"
GIT_CONFIG_VALUE_0=$(sed -n 's/^KERNEL_REPOSITORY=//p' "$tmp/pins.env")
export GIT_CONFIG_VALUE_0

only_tags() { # <signed|light> <tag>...
  local kind=$1 tag
  shift
  git_upstream tag -l | while read -r tag; do git_upstream tag -d "$tag" >/dev/null; done
  for tag; do
    if [ "$kind" = signed ]; then
      git_upstream tag -s -m "$tag" "$tag"
    else
      git_upstream tag --no-sign "$tag"
    fi
  done
}

update() { # runs update-kernel-pins.sh with a fresh work directory
  rm -rf "$tmp/work" "$tmp/new.env"
  (cd "$tmp" && WORK_DIR=$tmp/work PINS_FILE=$tmp/pins.env KERNEL_KEY_FILE=$tmp/key.asc \
    "$repo/scripts/update-kernel-pins.sh" "$tmp/new.env") >"$tmp/log" 2>&1
}

fail() {
  echo "FAIL: $*" >&2
  cat "$tmp/log" >&2
  exit 1
}

refused() { # <what> <expected message>
  ! update || fail "$1 was accepted"
  grep -qF -- "$2" "$tmp/log" || fail "$1: refused for another reason"
  [ ! -e "$tmp/new.env" ] || fail "$1: pins were written"
  [ ! -e "$tmp/pwned" ] || fail "$1: the tag name ran as a command"
  echo "refused: $1"
}

# shellcheck disable=SC2016 # the name itself holds the command substitution
hostile='kernel6.18-6.18.99-$(touch${IFS}pwned).amzn2023'

only_tags signed "$pinned" kernel6.18-6.18.66-1.1.amzn2023
update || fail "a newer signed tag was refused"
grep -qx 'KERNEL_TAG=kernel6.18-6.18.66-1.1.amzn2023' "$tmp/new.env" || fail "the newer tag was not taken"
echo "accepted: a newer signed tag"

only_tags signed "$pinned" "$hostile"
refused "a tag name with a command in it" "refusing unexpected tag name"

(cd "$tmp" && sed "s|^KERNEL_TAG=.*|KERNEL_TAG=$hostile|" pins.env >hostile.env &&
  ! WORK_DIR=$tmp/work PINS_FILE=$tmp/hostile.env "$repo/scripts/update-pins.sh" \
    20260101T000000Z "$tmp/new.env" >"$tmp/log" 2>&1) || fail "a hostile pins file was accepted"
grep -qF 'malformed value of KERNEL_TAG' "$tmp/log" || fail "hostile pins file: refused for another reason"
[ ! -e "$tmp/pwned" ] || fail "the pins file ran as a command"
echo "refused: a pins file with a command in a value"

only_tags signed "$pinned"
git_upstream tag --no-sign kernel6.18-6.18.66-1.1.amzn2023
refused "a newer lightweight tag, which has no signature" "lightweight tag"

only_tags signed kernel6.18-6.18.64-1.1.amzn2023
refused "a newest tag older than the pinned one" "older than the pinned"

only_tags light kernel6.18-6.18.66-1.1.amzn2023
refused "an unsigned repository" "lightweight tag"

gpg --batch --quiet --passphrase '' --quick-generate-key 'other <other@example.invalid>' \
  ed25519 sign never 2>/dev/null
other=$(gpg --batch --with-colons --list-keys other@example.invalid | awk -F: '$1 == "fpr" { print $10; exit }')
only_tags light
git_upstream -c user.signingkey="$other" tag -s -m x kernel6.18-6.18.66-1.1.amzn2023
refused "a tag signed by another key" "is not signed by"
