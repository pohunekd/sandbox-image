#!/bin/bash
# Writes a copy of the pins with the Ubuntu archive at the given time and the
# newest 6.18 kernel tag, for the monthly and on-demand rebuild.
# usage: update-pins.sh <YYYYMMDDThhmmssZ> <output file>
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

snapshot=$1 out=$2
[[ $snapshot =~ ^[0-9]{8}T[0-9]{6}Z$ ]] || die "not a snapshot time: $snapshot"

# Annotated tags are listed twice; the peeled line (^{}) names the commit.
latest=$(git ls-remote --tags "$KERNEL_REPOSITORY" 'refs/tags/kernel6.18-*' |
  grep '\^{}$' | sort -t/ -k3,3V | tail -n1)
[ -n "$latest" ] || die "no kernel6.18 tag in $KERNEL_REPOSITORY"
commit=${latest%%[[:space:]]*}
tag=${latest##*refs/tags/}
tag=${tag%'^{}'}

git_dir=$WORK_DIR/kernel.git
[ -d "$git_dir" ] || git init -q --bare "$git_dir"
git -C "$git_dir" fetch -q --depth 1 --no-tags "$KERNEL_REPOSITORY" "$commit"
archive=$DL_DIR/linux-$commit.tar
git -C "$git_dir" archive --format=tar -o "$archive" "$commit"
source_sha=$(sha256sum "$archive" | cut -d' ' -f1)

sed -e "s|^UBUNTU_SNAPSHOT=.*|UBUNTU_SNAPSHOT=$snapshot|" \
  -e "s|^KERNEL_TAG=.*|KERNEL_TAG=$tag|" \
  -e "s|^KERNEL_COMMIT=.*|KERNEL_COMMIT=$commit|" \
  -e "s|^KERNEL_SOURCE_SHA256=.*|KERNEL_SOURCE_SHA256=$source_sha|" \
  "$PINS_FILE" >"$out"
echo "Ubuntu $snapshot, kernel $tag ($commit)"
