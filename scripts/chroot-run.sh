#!/bin/bash
# Runs a command inside a tree. Must run under in_userns (lib.sh).
# usage: chroot-run.sh <tree> [<host path>:<tree path>]... -- <command> [args...]
set -euo pipefail
tree=$1
shift
mount --bind "$tree" "$tree"
while [ "$1" != -- ]; do
  source=${1%%:*} target=$tree${1#*:}
  if [ -d "$source" ]; then
    mkdir -p "$target"
  else
    [ -e "$target" ] || : >"$target"
  fi
  mount --bind "$source" "$target"
  shift
done
shift
mount -t proc proc "$tree/proc"
for node in null zero full urandom random; do
  [ -e "$tree/dev/$node" ] || : >"$tree/dev/$node"
  mount --bind "/dev/$node" "$tree/dev/$node"
done
exec env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LANG=C.UTF-8 TZ=UTC \
  chroot "$tree" "$@"
