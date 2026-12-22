#!/bin/bash
# Writes a copy of the pins with the Ubuntu archive at the given time, for the
# monthly and on-demand rebuild. The kernel pins stay as committed.
# usage: update-pins.sh <YYYYMMDDThhmmssZ> <output file>
# shellcheck source=scripts/lib.sh
source "$(dirname "$0")/lib.sh"

snapshot=$1 out=$2
[[ $snapshot =~ $(pin_pattern UBUNTU_SNAPSHOT) ]] || die "not a snapshot time"

sed -e "s|^UBUNTU_SNAPSHOT=.*|UBUNTU_SNAPSHOT=$snapshot|" "$PINS_FILE" >"$out"
load_pins "$out"
echo "Ubuntu archive at $snapshot"
