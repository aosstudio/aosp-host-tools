#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
[[ $(uname -sm) == "Linux $HOST_ARCH" ]]
case "$HOST_ARCH" in
  x86_64) baseline=-march=x86-64 ;;
  aarch64) baseline=-march=armv8-a ;;
  *) exit 2 ;;
esac
group=$1
jobs=$2
name=$3
python=${PYTHON:-python3}
umask 022
mkdir -p out/dist
work=$(mktemp -d "$root/out/$group.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export LC_ALL=C TZ=UTC TMPDIR="$work/tmp"
export NATIVE_FLAGS="$baseline -ffile-prefix-map=$work=/build"
if [[ $HOST_LIBC == musl ]]; then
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
mkdir -p "$package/share"
bash "scripts/$group.sh" "$root" "$work" "$package" "$jobs"
install -m 0644 locks/inputs.json "$package/share/inputs.json"
tar --create --format=gnu --sort=name --owner=0 --group=0 --numeric-owner \
  --mtime="@$SOURCE_DATE_EPOCH" -C "$work" "$name" | gzip -n > "$work/$name.tar.gz"
mv -- "$work/$name.tar.gz" "$root/out/dist/"
