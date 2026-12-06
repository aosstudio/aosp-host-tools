#!/usr/bin/env bash
set -euo pipefail

root=$1
work=$2
source_dir="$work/source"
package=$3
jobs=$4
tool_input="$root/out/inputs/tool"
mkdir -p "$package/bin" "$package/share/licenses"

tar -xzf "$tool_input/$GO_ASSET" -C "$work"
export GOROOT="$work/go" GOPATH="$work/gopath" GOCACHE="$work/go-cache"
export GO111MODULE=off GOAMD64=v1 GOENV=off GOTOOLCHAIN=local GOPROXY=off CGO_ENABLED=0
go="$GOROOT/bin/go"
"$go" version
if [[ $HOST_OS == macos ]]; then
  export GOOS=darwin GOARCH="$GO_TARGET_ARCH"
fi

# The upstream Go tools use import paths assigned by the AOSP bootstrap.
link_go_package() {
  local package_path="$GOPATH/src/$1"
  mkdir -p "$(dirname -- "$package_path")"
  ln -s -- "$source_dir/$2" "$package_path"
}
link_go_package android/soong build/soong
link_go_package github.com/google/blueprint build/blueprint
link_go_package rbcrun build/make/tools/rbcrun
link_go_package google.golang.org/protobuf external/golang-protobuf
link_go_package github.com/google/go-cmp external/go-cmp
link_go_package github.com/akrylysov/pogreb external/pogreb
link_go_package go.starlark.net external/starlark-go

"$go" build -trimpath -p "$jobs" -o "$package/bin/soong_ui" android/soong/cmd/soong_ui
"$go" build -trimpath -p "$jobs" -o "$package/bin/release-config" android/soong/cmd/release_config/release_config
"$go" build -trimpath -p "$jobs" -o "$package/bin/mk2rbc" android/soong/mk2rbc/mk2rbc
"$go" build -trimpath -p "$jobs" -o "$package/bin/rbcrun" rbcrun/rbcrun
"$go" build -trimpath -p "$jobs" -o "$package/bin/soong_zip" android/soong/zip/cmd
for tool in sbox merge_zips zipsync; do
  "$go" build -trimpath -p "$jobs" -o "$package/bin/$tool" "android/soong/cmd/$tool"
done

kati_commit=81362a8030f5639195cda24a3e651892c0a185f4
if [[ $HOST_OS == macos ]]; then
  NATIVE_FLAGS+=" -arch $MACOS_ARCH"
fi
(
  cd "$source_dir/external/kati"
  patch --batch -p1 -i "$root/patches/ckati-handle-empty-file.patch"
  "$BUILD_MAKE" -j"$jobs" KATI_VERSION="$kati_commit" \
    KATI_CXX="$NATIVE_CXX" KATI_LD="$NATIVE_CXX" \
    KATI_CXXFLAGS="-O2 -MMD -MP -DNOLOG -D_GLIBCXX_ASSERTIONS $NATIVE_FLAGS" ckati
  install -m 0755 ckati "$package/bin/ckati"
)
(
  cd "$source_dir/external/ninja"
  patch --batch -p1 -i "$root/patches/ninja-python-313.patch"
  mkdir -p "$work/host-bin"
  ln -sf -- "$(command -v "${PYTHON:-python3}")" "$work/host-bin/python"
  export PATH="$work/host-bin:$PATH"
  if [[ $HOST_OS == macos ]]; then
    # Darwin debug maps retain the absolute object paths and their timestamps.
    CXX="$NATIVE_CXX" CXXFLAGS="-O2 -g0 $NATIVE_FLAGS" "${PYTHON:-python3}" configure.py --with-python=python3
    ninja -j"$jobs" ninja
  else
    CXX="$NATIVE_CXX" CFLAGS="-O2 $NATIVE_FLAGS" "${PYTHON:-python3}" configure.py --bootstrap
  fi
  install -m 0755 ninja "$package/bin/ninja"
)
(
  cd "$source_dir/external/toybox"
  if [[ $HOST_OS == macos ]]; then
    "$BUILD_MAKE" macos_defconfig CC="$NATIVE_CC" CFLAGS="$NATIVE_FLAGS"
    CPUS=$jobs "$BUILD_MAKE" CC="$NATIVE_CC" CFLAGS="$NATIVE_FLAGS"
  else
    cp config-linux .config
    "$BUILD_MAKE" silentoldconfig </dev/null
    # Keep the ELF ABI notes for the baseline check.
    "$BUILD_MAKE" -j"$jobs" CC="$NATIVE_CC" CFLAGS="$NATIVE_FLAGS" STRIP='strip -s -R .comment'
  fi
  install -m 0755 toybox "$package/bin/toybox"
)

while IFS='|' read -r name license; do
  install -m 0644 "$license" "$package/share/licenses/$name"
done <<EOF_LICENSES
Go|$GOROOT/LICENSE
Soong|$source_dir/build/soong/licenses/LICENSE
Blueprint|$source_dir/build/blueprint/LICENSE
Go-Protobuf|$source_dir/external/golang-protobuf/LICENSE
Starlark|$source_dir/external/starlark-go/LICENSE
Pogreb|$source_dir/external/pogreb/LICENSE
Go-cmp|$source_dir/external/go-cmp/LICENSE
Kati|$source_dir/external/kati/LICENSE
Ninja|$source_dir/external/ninja/COPYING
Toybox|$source_dir/external/toybox/LICENSE
EOF_LICENSES
