# shellcheck shell=bash
# The kernel tag in the upstream repository. Source after lib.sh; do not run it.

KERNEL_KEY_FILE=${KERNEL_KEY_FILE:-$REPO_ROOT/config/kernel/signing-key.asc}
KERNEL_GIT_DIR=$WORK_DIR/kernel.git

# Fetches a tag and fails unless it is an annotated tag of that name, signed by
# the pinned key. Prints the commit it names.
signed_tag_commit() { # <tag>
  local ref=refs/tags/$1 home status
  [ -d "$KERNEL_GIT_DIR" ] || git init -q --bare "$KERNEL_GIT_DIR"
  git -C "$KERNEL_GIT_DIR" rev-parse -q --verify "$ref" >/dev/null ||
    git -C "$KERNEL_GIT_DIR" fetch -q --depth 1 --no-tags "$KERNEL_REPOSITORY" "$ref:$ref" ||
    die "cannot fetch tag $1"
  [ "$(git -C "$KERNEL_GIT_DIR" cat-file -t "$ref")" = tag ] ||
    die "tag $1 is a lightweight tag, which carries no signature"
  # A signed tag of another name must not pass under this one.
  git -C "$KERNEL_GIT_DIR" cat-file tag "$ref" | sed '/^$/q' | grep -qxF "tag $1" ||
    die "tag $1 holds the signature of another tag"

  home=$(mktemp -d "$WORK_DIR/gnupg.XXXXXX")
  GNUPGHOME=$home gpg --batch --quiet --import "$KERNEL_KEY_FILE" 2>/dev/null ||
    die "cannot import $KERNEL_KEY_FILE"
  # A signature made before its key expired stays valid: gpg then reports
  # EXPKEYSIG along with VALIDSIG, whose last field is the primary key.
  status=$(GNUPGHOME=$home git -C "$KERNEL_GIT_DIR" -c gpg.format=openpgp \
    -c gpg.openpgp.program=gpg verify-tag --raw "$ref" 2>&1) || true
  GNUPGHOME=$home gpgconf --kill all
  rm -rf "$home"
  if grep -qE '^\[GNUPG:\] (BADSIG|ERRSIG|REVKEYSIG) ' <<<"$status" ||
    ! grep -qE "^\[GNUPG:\] VALIDSIG .* $KERNEL_SIGNING_KEY\$" <<<"$status"; then
    die "tag $1 is not signed by $KERNEL_SIGNING_KEY"
  fi
  git -C "$KERNEL_GIT_DIR" rev-parse "$ref^{commit}"
}
