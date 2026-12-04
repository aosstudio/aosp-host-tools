#!/bin/sh
set -eu

apk add --no-cache alsa-lib bash binutils bsd-compat-headers build-base ca-certificates clang21 cmake coreutils \
    curl expat-dev expat-static file freetype git grep libc++-dev libc++-static \
    libpng-dev libpng-static linux-headers llvm21 llvm-libunwind-dev llvm-libunwind-static ninja \
    openssl-dev patch pkgconf protoc python3 py3-protobuf tar unzip xz zlib-dev zlib-static
