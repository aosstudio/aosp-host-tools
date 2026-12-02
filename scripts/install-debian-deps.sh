#!/usr/bin/env bash
set -euo pipefail

packages=(clang-21/trixie-backports build-essential pkg-config patch libssl-dev)
case "$1" in
  bootstrap) ;;
  generators)
    packages+=(llvm-21/trixie-backports cmake ninja-build zlib1g-dev libpng-dev
      libexpat1-dev protobuf-compiler python3-protobuf xz-utils
      libc++-22-dev libc++abi-22-dev libunwind-22-dev)
    ;;
  *) exit 2 ;;
esac

printf '%s\n' 'deb [signed-by=/usr/share/keyrings/debian-archive-keyring.gpg] https://deb.debian.org/debian trixie-backports main' \
  > /etc/apt/sources.list.d/aosstudio-backports.list
apt-get update
apt-get install --yes --no-install-recommends "${packages[@]}"
