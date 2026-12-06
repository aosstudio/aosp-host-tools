#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
case "$HOST_OS:$HOST_ARCH" in
  macos:aarch64|macos:x86_64)
    [[ $(uname -sm) == 'Darwin arm64' ]]
    if [[ -z ${DEVELOPER_DIR:-} && -d /Applications/Xcode_$MACOS_XCODE_VERSION.app/Contents/Developer ]]; then
      export DEVELOPER_DIR=/Applications/Xcode_$MACOS_XCODE_VERSION.app/Contents/Developer
    fi
    if [[ $(xcodebuild -version) != "Xcode $MACOS_XCODE_VERSION"$'\n'"Build version $MACOS_XCODE_BUILD" ]]; then
      printf 'Select Xcode %s (%s) with DEVELOPER_DIR.\n' "$MACOS_XCODE_VERSION" "$MACOS_XCODE_BUILD" >&2
      exit 1
    fi
    unset TOOLCHAINS
    export SDKROOT
    SDKROOT=$(xcrun --sdk "macosx$MACOS_XCODE_VERSION" --show-sdk-path)
    NATIVE_CC=clang NATIVE_CXX=clang++
    build_make=gmake
    archive_tar=gtar
    baseline=""
    ;;
  linux:x86_64|linux:aarch64)
    [[ $(uname -sm) == "Linux $HOST_ARCH" ]]
    NATIVE_CC=clang-21 NATIVE_CXX=clang++-21
    build_make='make'
    archive_tar=tar
    if [[ $HOST_ARCH == x86_64 ]]; then
      baseline=-march=x86-64
    else
      baseline=-march=armv8-a
    fi
    ;;
  *) exit 2 ;;
esac
export BUILD_MAKE="$build_make" NATIVE_CC NATIVE_CXX
group=$1
jobs=$2
name=$3
python=${PYTHON:-python3}
umask 022
mkdir -p out/dist
work=$(mktemp -d "$root/out/$group.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export LC_ALL=C TZ=UTC COPYFILE_DISABLE=1 TMPDIR="$work/tmp"
export NATIVE_FLAGS="${baseline:+$baseline }-ffile-prefix-map=$work=/build"
if [[ $HOST_OS == linux && $HOST_LIBC == musl ]]; then
  NATIVE_FLAGS+=' -D_LARGEFILE64_SOURCE'
fi
unset JDK_JAVA_OPTIONS JAVA_TOOL_OPTIONS _JAVA_OPTIONS CLASSPATH
mkdir -p "$TMPDIR"
case "$group" in
  bootstrap) inputs=(bootstrap) ;;
  generators) inputs=(bootstrap generators) ;;
  java) inputs=(java) ;;
  *) exit 2 ;;
esac
"$python" scripts/inputs.py "${inputs[@]}" --source "$work/source"
package="$work/$name"
bash "scripts/$group.sh" "$root" "$work" "$package" "$jobs"
"$archive_tar" --create --format=gnu --sort=name --owner=0 --group=0 --numeric-owner \
  --mtime="@$SOURCE_DATE_EPOCH" -C "$work" "$name" | gzip -n > "$work/$name.tar.gz"
mv -- "$work/$name.tar.gz" "$root/out/dist/"
