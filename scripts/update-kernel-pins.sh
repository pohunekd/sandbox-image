#!/bin/bash
# Writes a copy of the pins with the newest 6.18 kernel tag of the upstream
# repository. A new kernel is built and released only once a person has committed
# these pins. Fails on a tag name of an unexpected form, on a newest tag that is
# not signed by the pinned key, and on one older than the pinned tag.
# usage: update-kernel-pins.sh <output file>
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"
# shellcheck source=scripts/kernel-tag.sh
source "$REPO_ROOT/scripts/kernel-tag.sh"

out=$1
pattern=$(pin_pattern KERNEL_TAG)

# Lightweight tags are listed once, annotated ones a second time with ^{}.
listing=$(git ls-remote --tags "$KERNEL_REPOSITORY" 'refs/tags/kernel6.18-*')
tags=()
while read -r _ ref; do
  tag=${ref#refs/tags/}
  tag=${tag%'^{}'}
  # Upstream marks a withdrawn tag with this suffix.
  [[ $tag == *-dontuse ]] && continue
  [[ $tag =~ $pattern ]] || die "refusing unexpected tag name: $(printf '%q' "$tag")"
  tags+=("$tag")
done <<<"$listing"
[ "${#tags[@]}" -gt 0 ] || die "no kernel6.18 tag in $KERNEL_REPOSITORY"

latest=$(printf '%s\n' "${tags[@]}" | sort -V | tail -n1)
oldest=$(printf '%s\n' "$latest" "$KERNEL_TAG" | sort -V | head -n1)
[[ $latest == "$KERNEL_TAG" || $oldest == "$KERNEL_TAG" ]] ||
  die "the newest upstream tag $latest is older than the pinned $KERNEL_TAG"

commit=$(signed_tag_commit "$latest")
[[ $commit =~ $(pin_pattern KERNEL_COMMIT) ]] || die "tag $latest names no commit"
archive=$DL_DIR/linux-$commit.tar
git -C "$KERNEL_GIT_DIR" archive --format=tar -o "$archive" "$commit"
source_sha=$(sha256sum "$archive" | cut -d' ' -f1)

sed -e "s|^KERNEL_TAG=.*|KERNEL_TAG=$latest|" \
  -e "s|^KERNEL_COMMIT=.*|KERNEL_COMMIT=$commit|" \
  -e "s|^KERNEL_SOURCE_SHA256=.*|KERNEL_SOURCE_SHA256=$source_sha|" \
  "$PINS_FILE" >"$out"
load_pins "$out"
echo "newest kernel tag: $latest ($commit)"
