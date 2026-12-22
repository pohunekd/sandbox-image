#!/bin/bash
# The part of make-tree.sh that runs under in_userns.
set -euo pipefail
tree=$1 tarball=$2 mirror=$3 suite=$4
shift 4

tar -C "$tree" --numeric-owner -xzf "$tarball"

sources=$tree/etc/apt/sources.list.d/ubuntu.sources
cp -a "$sources" "$tree/root/ubuntu.sources.orig"
cat >"$sources" <<EOF
Types: deb
URIs: $mirror
Suites: $suite $suite-updates $suite-security
Components: main universe
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
Check-Valid-Until: no
EOF
# The base tree has no CA certificates, so apt borrows the host's for transport.
# Package integrity comes from the archive signature.
cp /etc/ssl/certs/ca-certificates.crt "$tree/root/ca.crt"
printf '#!/bin/sh\nexit 101\n' >"$tree/usr/sbin/policy-rc.d"
chmod 755 "$tree/usr/sbin/policy-rc.d"
resolv=$(mktemp)
cp /etc/resolv.conf "$resolv"
created_resolv=
if [ ! -e "$tree/etc/resolv.conf" ]; then
  created_resolv=1
fi

# shellcheck disable=SC2016 # expanded by the shell inside the tree
"$(dirname "$0")/chroot-run.sh" "$tree" "$resolv:/etc/resolv.conf" -- /bin/sh -ec '
  export DEBIAN_FRONTEND=noninteractive
  apt() {
    apt-get -qq -o APT::Sandbox::User=root -o Acquire::https::CAInfo=/root/ca.crt \
      -o Acquire::Retries=3 -o Dpkg::Use-Pty=0 -o APT::Install-Recommends=false "$@"
  }
  # Without --error-on a timeout or a server error on one index is only a warning,
  # and the tree would be built from the other indexes.
  apt update --error-on=any
  { apt -y dist-upgrade && apt -y install "$@"; } >/root/apt.log 2>&1 || { tail -40 /root/apt.log; exit 1; }
  apt clean
' sh "$@"
rm -f "$resolv"

mv "$tree/root/ubuntu.sources.orig" "$sources"
[ -z "$created_resolv" ] || rm -f "$tree/etc/resolv.conf"
rm "$tree/root/ca.crt" "$tree/root/apt.log" "$tree/usr/sbin/policy-rc.d"
