#!/usr/bin/env bash
set -euo pipefail
launcher=$0
while [[ -L $launcher ]]; do
  target=$(readlink -- "$launcher")
  case "$target" in
    /*) launcher=$target ;;
    *) launcher="$(dirname -- "$launcher")/$target" ;;
  esac
done
tool=${launcher##*/}
root=$(cd -P -- "$(dirname -- "$launcher")/.." && pwd)
java_args=()
while [[ ${1-} == -J* ]]; do
  option=${1#-J}
  java_args+=("-${option#-}")
  shift
done
java=${JAVA_HOME:+$JAVA_HOME/bin/}java
exec "$java" ${java_args[@]+"${java_args[@]}"} -jar "$root/framework/$tool.jar" "$@"
