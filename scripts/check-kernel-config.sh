#!/bin/bash
# Fails when a kernel configuration does not satisfy every line of a requirement
# list: `CONFIG_X=y` must be built in, `# CONFIG_X is not set` must be off.
# usage: check-kernel-config.sh <kernel config> <required list>
set -euo pipefail
config=$1 required=$2
[ -s "$config" ] || { echo "error: no kernel configuration in $config" >&2; exit 1; }

checked=0 failed=0
while IFS= read -r line; do
  if [[ $line =~ ^(CONFIG_[A-Za-z0-9_]+)=(.+)$ ]]; then
    grep -qxF -- "$line" "$config" || { echo "missing: $line" >&2; failed=1; }
  elif [[ $line =~ ^\#\ (CONFIG_[A-Za-z0-9_]+)\ is\ not\ set$ ]]; then
    # An option that does not appear at all is off as well.
    ! grep -q "^${BASH_REMATCH[1]}=" "$config" || { echo "must be off: ${BASH_REMATCH[1]}" >&2; failed=1; }
  else
    continue
  fi
  checked=$((checked + 1))
done <"$required"

[ "$checked" -gt 0 ] || { echo "error: $required names no option" >&2; exit 1; }
[ "$failed" -eq 0 ] || exit 1
echo "kernel configuration: $checked required options are as listed"
