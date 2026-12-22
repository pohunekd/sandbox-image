# shellcheck shell=bash
# Reads a pins file as data. Source this file; do not run it.
#
# Some values come from upstream repositories (a tag name is chosen by whoever can
# push a tag), so a pins file is never executed: every line is parsed, and every
# value has to match the pattern of its name.

pin_pattern() { # <name>
  case $1 in
    UBUNTU_SNAPSHOT) echo '^[0-9]{8}T[0-9]{6}Z$' ;;
    UBUNTU_SUITE) echo '^[a-z]+$' ;;
    UBUNTU_BASE_VERSION) echo '^[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$' ;;
    KERNEL_REPOSITORY) echo '^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' ;;
    KERNEL_TAG) echo '^kernel6\.18-6\.18\.[0-9]+-[0-9]+\.[0-9]+\.amzn2023$' ;;
    KERNEL_COMMIT) echo '^[0-9a-f]{40}$' ;;
    KERNEL_SIGNING_KEY) echo '^[0-9A-F]{40}$' ;;
    BOOT_CONTAINER_IMAGE) echo '^[a-z0-9._/-]+@sha256:[0-9a-f]{64}$' ;;
    FIRECRACKER_VERSION | NODE_VERSION | RUST_VERSION | UV_VERSION | PYTHON_VERSION | BUN_VERSION)
      echo '^[0-9]+\.[0-9]+\.[0-9]+$'
      ;;
    PYTHON_BUILD_STANDALONE_RELEASE) echo '^[0-9]{8}$' ;;
    UBUNTU_BASE_SHA256_amd64 | UBUNTU_BASE_SHA256_arm64 | KERNEL_SOURCE_SHA256 | \
      FIRECRACKER_SHA256_x86_64 | FIRECRACKER_SHA256_aarch64 | \
      FIRECRACKER_CONFIG_SHA256_x86_64 | FIRECRACKER_CONFIG_SHA256_aarch64 | \
      FIRECRACKER_CONFIG_SHA256_ci | NODE_SHA256_x86_64 | NODE_SHA256_aarch64 | \
      RUST_SHA256_x86_64 | RUST_SHA256_aarch64 | UV_SHA256_x86_64 | UV_SHA256_aarch64 | \
      PYTHON_SHA256_x86_64 | PYTHON_SHA256_aarch64 | BUN_SHA256_x86_64 | BUN_SHA256_aarch64)
      echo '^[0-9a-f]{64}$'
      ;;
    *) return 1 ;;
  esac
}

pin_names=(
  UBUNTU_SNAPSHOT UBUNTU_SUITE UBUNTU_BASE_VERSION UBUNTU_BASE_SHA256_amd64 UBUNTU_BASE_SHA256_arm64
  KERNEL_REPOSITORY KERNEL_TAG KERNEL_COMMIT KERNEL_SOURCE_SHA256 KERNEL_SIGNING_KEY
  FIRECRACKER_VERSION FIRECRACKER_SHA256_x86_64 FIRECRACKER_SHA256_aarch64
  FIRECRACKER_CONFIG_SHA256_x86_64 FIRECRACKER_CONFIG_SHA256_aarch64 FIRECRACKER_CONFIG_SHA256_ci
  BOOT_CONTAINER_IMAGE
  NODE_VERSION NODE_SHA256_x86_64 NODE_SHA256_aarch64
  RUST_VERSION RUST_SHA256_x86_64 RUST_SHA256_aarch64
  UV_VERSION UV_SHA256_x86_64 UV_SHA256_aarch64
  PYTHON_BUILD_STANDALONE_RELEASE PYTHON_VERSION PYTHON_SHA256_x86_64 PYTHON_SHA256_aarch64
  BUN_VERSION BUN_SHA256_x86_64 BUN_SHA256_aarch64
)

# Sets one shell variable per pin. Returns non-zero, naming the reason, on an
# unknown, repeated, missing or malformed entry.
load_pins() { # <file>
  local line name value pattern seen=' '
  [ -r "$1" ] || { echo "error: cannot read $1" >&2; return 1; }
  while IFS= read -r line || [ -n "$line" ]; do
    [[ -z $line || $line == '#'* ]] && continue
    [[ $line == *=* ]] || { echo "error: $1: not a NAME=value line" >&2; return 1; }
    name=${line%%=*} value=${line#*=}
    pattern=$(pin_pattern "$name") || { echo "error: $1: unknown pin" >&2; return 1; }
    [[ $seen != *" $name "* ]] || { echo "error: $1: $name is set twice" >&2; return 1; }
    [[ $value =~ $pattern ]] || { echo "error: $1: malformed value of $name" >&2; return 1; }
    printf -v "$name" '%s' "$value"
    seen+="$name "
  done <"$1"
  for name in "${pin_names[@]}"; do
    [[ $seen == *" $name "* ]] || { echo "error: $1: $name is missing" >&2; return 1; }
  done
}
