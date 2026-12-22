#!/bin/bash
# The part of build-rootfs.sh that runs inside the builder tree: lists packages
# and licences of /mnt/root, removes what differs between runs and writes the
# ext4 image to /build.
set -euo pipefail
epoch=$1 size_mib=$2 uuid=$3 zstd_level=$4 kernel_repository=$5 kernel_tag=$6 kernel_commit=$7
root=/mnt/root
export LC_ALL=C

normalized_tar() { # <directory> <output> [tar option...]
  local directory=$1 output=$2
  shift 2
  tar --sort=name --mtime="@$epoch" --clamp-mtime --numeric-owner --format=pax \
    --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime \
    "$@" -C "$directory" -cf "$output" .
}

dpkg-query --admindir="$root/var/lib/dpkg" -W \
  -f '${db:Status-Abbrev}\t${binary:Package}\t${Version}\t${source:Package}\t${source:Version}\n' |
  awk -F'\t' -v OFS='\t' '$1 ~ /^ii/ { print $2, $3, $4, $5 }' | sort >/build/packages.tsv

# One copyright file per package, and a summary of the licence names those files
# declare in the machine readable format.
mkdir -p /build/licences/copyright
mv /build/kernel-licences /build/licences/kernel
printf 'package\tversion\tsource\tsource_version\tlicences\n' >/build/licences/licences.tsv
while IFS=$'\t' read -r package version source source_version; do
  name=${package%%:*}
  chroot "$root" cat "/usr/share/doc/$name/copyright" >"/build/licences/copyright/$name" ||
    { echo "error: package $name has no copyright file" >&2; exit 1; }
  declared=$(sed -n 's/^License:[[:space:]]*\(.\+\)$/\1/p' "/build/licences/copyright/$name" |
    sort -u | paste -sd';' -)
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$version" "$source" "$source_version" \
    "${declared:-see the copyright file}" >>/build/licences/licences.tsv
done </build/packages.tsv
cat >/build/licences/kernel/SOURCE <<EOF
The guest kernel is licensed under GPL-2.0 with the Linux syscall note.
Its exact source is commit $kernel_commit (tag $kernel_tag) of
$kernel_repository
The release that holds the kernel also holds that source as linux-<version>.tar.zst.
The source of every Ubuntu package is in the archive at snapshot.ubuntu.com
under the names in the source and source_version columns of licences.tsv.
EOF
normalized_tar /build/licences /build/licences.tar --owner=0 --group=0
gzip -n -9 -f /build/licences.tar

cd "$root"
find var/log var/lib/apt/lists var/cache/apt dev tmp var/tmp run -xdev ! -type d -delete
rm -rf root/.cache root/.npm
rm -f var/cache/ldconfig/aux-cache var/cache/debconf/*-old var/lib/dpkg/*-old etc/.pwd.lock \
  etc/passwd- etc/shadow- etc/group- etc/gshadow- etc/subuid- etc/subgid- var/lib/dbus/machine-id
find . -xdev -name '*.pyc' -delete
find . -xdev -name __pycache__ -type d -empty -delete
[ ! -e etc/machine-id ] || : >etc/machine-id
# The third field of shadow is the day of the last password change.
awk -F: -v OFS=: -v day=$((epoch / 86400)) '$3 != "" { $3 = day } { print }' etc/shadow >/build/shadow
cat /build/shadow >etc/shadow
cd /build

# mke2fs reads the tree from the archive, which fixes the order of the entries and
# leaves out inode change times.
normalized_tar "$root" /build/rootfs.tar --xattrs --xattrs-include='*'
rm -f rootfs.ext4
LC_ALL=C.UTF-8 SOURCE_DATE_EPOCH=$epoch E2FSPROGS_FAKE_TIME=$epoch \
  mke2fs -q -F -t ext4 -O '^has_journal' -m 0 -U "$uuid" -E "hash_seed=$uuid,lazy_itable_init=0" \
  -d rootfs.tar rootfs.ext4 "${size_mib}M"
rm rootfs.tar shadow
zstd -q -T1 "-$zstd_level" -f rootfs.ext4 -o rootfs.ext4.zst
