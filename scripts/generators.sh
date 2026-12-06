#!/usr/bin/env bash
set -euo pipefail

root=$1
work=$2
package=$3
jobs=$4
source_dir="$work/source"
cache="$root/out/inputs/tool"
python=${PYTHON:-python3}
mkdir -p "$package/bin" "$package/share/licenses" "$work/generated" "$work/rust" "$work/jdk"
tar -xzf "$cache/$JDK_ASSET" -C "$work/jdk"

tar -xzf "$root/out/dist/$BOOTSTRAP_PACKAGE.tar.gz" -C "$work"
bootstrap_bin="$work/$BOOTSTRAP_PACKAGE/bin"
release="$work/release"
mkdir "$release"
(
  cd "$source_dir"
  "$bootstrap_bin/release-config" --quiet --product sdk --release cp2a --variant userdebug \
    --out_dir "$release" --map build/release/release_config_map.textproto
)
release_flags="$release/release_config-sdk-cp2a.varmk"
grep -F 'RELEASE_PLATFORM_SDK_VERSION :=$= 37' "$release_flags"

rust_components=("rustc-1.93.0-$RUST_HOST_TRIPLET" "cargo-1.93.0-$RUST_HOST_TRIPLET"
  "rust-std-1.93.0-$RUST_HOST_TRIPLET")
if [[ $RUST_TRIPLET != "$RUST_HOST_TRIPLET" ]]; then
  rust_components+=("rust-std-1.93.0-$RUST_TRIPLET")
fi
for archive in "${rust_components[@]}"; do
  tar -xJf "$cache/$archive.tar.xz" -C "$work"
  bash "$work/$archive/install.sh" --prefix="$work/rust" --disable-ldconfig >/dev/null
done
export PATH="$work/rust/bin:$PATH"
export CARGO_HOME="$work/cargo" CARGO_TARGET_DIR="$work/cargo-target"
export CC="$NATIVE_CC" CXX="$NATIVE_CXX"
cargo_target=$(tr '[:lower:]' '[:upper:]' <<< "$RUST_TRIPLET")
export "CARGO_TARGET_${cargo_target//-/_}_LINKER=$CC"
export CFLAGS="$NATIVE_FLAGS" CXXFLAGS="$NATIVE_FLAGS"
if [[ $HOST_LIBC == musl ]]; then
  # cc-rs supplies the Rust triple. Use Clang's native triple to locate Alpine's C++ headers.
  compiler_target=$("$CXX" -dumpmachine)
  CXXFLAGS+=" --target=$compiler_target"
fi
export RUSTFLAGS="--remap-path-prefix=$work=/build"
if [[ $HOST_OS == macos ]]; then
  # Xcode 27's strip can misalign Rust proc-macro dylibs.
  # https://github.com/rust-lang/rust/issues/157750
  export CARGO_PROFILE_RELEASE_BUILD_OVERRIDE_STRIP=none
  # Omit path-dependent debug maps before the linker computes LC_UUID.
  RUSTFLAGS+=' -Clink-arg=-Wl,-S'
fi
if [[ $RUST_HOST_TRIPLET == x86_64-* ]]; then
  RUSTFLAGS+=' -Ctarget-cpu=x86-64'
fi
rustc --version
"$python" "$root/scripts/crates.py" "$work" "$package/share/licenses"
mkdir -p "$CARGO_HOME"
cat > "$CARGO_HOME/config.toml" <<EOF_CARGO
[source.crates-io]
replace-with = "vendor"

[source.vendor]
directory = "$work/vendor"

[net]
offline = true
EOF_CARGO

(
  cd "$source_dir/build/make/tools/aconfig"
  patch --batch -p1 -i "$root/patches/aconfig-host-cargo.patch"
  mv -- Cargo.toml "$source_dir/Cargo.toml"
  cd "$source_dir"
  cp -- "$root/locks/aconfig-Cargo.lock" Cargo.lock
  mkdir -p "$source_dir/prebuilts/sdk"
  cargo build --frozen --release --jobs "$jobs" --package aconfig
  if [[ $RUST_TRIPLET != "$RUST_HOST_TRIPLET" ]]; then
    RUSTFLAGS="$RUSTFLAGS -Ctarget-cpu=x86-64" cargo build --frozen --release --jobs "$jobs" \
      --package aconfig --target "$RUST_TRIPLET"
  fi
)
host_aconfig="$CARGO_TARGET_DIR/release/aconfig"
target_aconfig="$host_aconfig"
if [[ $RUST_TRIPLET != "$RUST_HOST_TRIPLET" ]]; then
  target_aconfig="$CARGO_TARGET_DIR/$RUST_TRIPLET/release/aconfig"
fi
install -m 0755 "$target_aconfig" "$package/bin/aconfig"
flags_app="$work/flags-app"
mkdir -p "$flags_app/protos"
install -m 0644 "$source_dir/build/soong/scripts/aconfig-to-metalava-flags.py" "$flags_app/__main__.py"
proto_dir="$source_dir/build/make/tools/aconfig/aconfig_protos"
install -m 0755 "$cache/$PROTOC_ASSET" "$work/protoc"
"$work/protoc" --version
if [[ $HOST_OS == macos ]]; then
  "$work/protoc" -I "$proto_dir" --python_out="$flags_app" "$proto_dir/protos/aconfig.proto"
  find "$flags_app" -exec touch -t "$(date -u -r "$SOURCE_DATE_EPOCH" '+%Y%m%d%H%M.%S')" {} +
  flags_interpreter='/usr/bin/env python3'
else
  protoc -I "$proto_dir" --python_out="$flags_app" "$proto_dir/protos/aconfig.proto"
  find "$flags_app" -exec touch -d "@$SOURCE_DATE_EPOCH" {} +
  flags_interpreter=/usr/bin/python3
fi
"$python" -m zipapp "$flags_app" -p "$flags_interpreter" -o "$package/bin/aconfig-to-metalava-flags"
bash "$root/scripts/resource-flags.sh" "$source_dir" "$work" "$host_aconfig" "$release_flags"
"$package/bin/aconfig-to-metalava-flags" "$work/android-content-res.pb" > "$work/metalava-flags.xml"
grep -F 'android.content.res' "$work/metalava-flags.xml" >/dev/null

if [[ $HOST_OS == macos ]]; then
  tar -xzf "$cache/libpng-1.6.59.tar.gz" -C "$work"
  cmake_flags=(
    "-DCMAKE_OSX_ARCHITECTURES=$MACOS_ARCH"
    "-DCMAKE_OSX_SYSROOT=$SDKROOT"
    "-DCMAKE_OSX_DEPLOYMENT_TARGET=$MACOSX_DEPLOYMENT_TARGET"
    "-DCMAKE_CXX_FLAGS=$NATIVE_FLAGS"
    "-DZLIB_LIBRARY=$SDKROOT/usr/lib/libz.tbd"
    "-DZLIB_INCLUDE_DIR=$SDKROOT/usr/include"
    "-DEXPAT_LIBRARY=$SDKROOT/usr/lib/libexpat.tbd"
    "-DEXPAT_INCLUDE_DIR=$SDKROOT/usr/include"
  )
else
  case "$HOST_LIBC" in
    gnu)
      libcxx="/usr/lib/$HOST_TRIPLET"
      cpp_headers=/usr/lib/llvm-22/include/c++/v1
      llvm_ar=llvm-ar-21
      ;;
    musl)
      libcxx=/usr/lib
      cpp_headers=/usr/include/c++/v1
      llvm_ar=/usr/lib/llvm21/bin/llvm-ar
      ;;
    *) exit 2 ;;
  esac
  mkdir "$work/static-runtime"
  (
    cd "$work/static-runtime"
    printf 'CREATE libc++.a\nADDLIB %s/libc++.a\nADDLIB %s/libc++abi.a\nADDLIB %s/libunwind.a\nSAVE\nEND\n' \
      "$libcxx" "$libcxx" "$libcxx" | "$llvm_ar" -M
  )
  cmake_flags=(
    "-DCMAKE_CXX_FLAGS=$NATIVE_FLAGS -stdlib=libc++ -nostdinc++ -isystem $cpp_headers"
    "-DCMAKE_EXE_LINKER_FLAGS=-L$work/static-runtime -static-libstdc++"
  )
fi

cmake -S "$root/native" -B "$work/aapt2" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release "-DCMAKE_C_COMPILER=$CC" "-DCMAKE_CXX_COMPILER=$CXX" \
  "${cmake_flags[@]}" -DCMAKE_CXX_FLAGS_RELEASE='-O2 -DNDEBUG' \
  "-DAOSP_SOURCE=$source_dir" "-DAOSP_WORK=$work" "-DAOSP_JDK=$work/jdk" "-DAOSP_PROTOC=$work/protoc"
cmake --build "$work/aapt2" --parallel "$jobs" --target aapt2
install -m 0755 "$work/aapt2/aapt2" "$package/bin/aapt2"
if [[ $RUST_TRIPLET == "$RUST_HOST_TRIPLET" ]]; then
  "$package/bin/aapt2" version
fi

install -m 0644 "$source_dir/build/soong/licenses/LICENSE" "$package/share/licenses/AOSP"
for project in external/{abseil-cpp,fmtlib,protobuf,rust/cxx} system/{libbase,libziparchive}; do
  for notice in "$source_dir/$project"/LICENSE* "$source_dir/$project"/NOTICE*; do
    [[ -f "$notice" ]] || continue
    install -m 0644 "$notice" "$package/share/licenses/${project//\//-}-${notice##*/}"
  done
done
if [[ $HOST_OS == macos ]]; then
  install -m 0644 "$work/libpng-1.6.59/LICENSE" "$package/share/licenses/libpng"
elif [[ $HOST_LIBC == gnu ]]; then
  for library in /usr/share/doc/{libc++-22-dev,libc++abi-22-dev,libunwind-22-dev}; do
    install -m 0644 "$library/copyright" "$package/share/licenses/${library##*/}"
  done
  install -m 0644 /usr/share/doc/zlib1g-dev/copyright "$package/share/licenses/zlib"
  install -m 0644 /usr/share/doc/libpng-dev/copyright "$package/share/licenses/libpng"
  install -m 0644 /usr/share/doc/libexpat1-dev/copyright "$package/share/licenses/expat"
else
  install -m 0644 "$cache"/alpine-*-LICENSE "$package/share/licenses/"
fi
