#!/usr/bin/env bash
# Maintainer release build. Users load these libraries directly from the package.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $(uname -s) != Darwin ]]; then
  echo "Building the full distribution requires macOS and codesign." >&2
  exit 1
fi

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/native"

# Always link from a clean build, even after a toolchain or linker change.
export LC_ALL=C
export CARGO_TARGET_DIR="$stage/target"
export CARGO_PROFILE_RELEASE_PANIC=abort
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1

{
  shasum -a 256 core/Cargo.toml core/Cargo.lock tool/*.sh
  find core/src -type f -name '*.rs' | sort | xargs shasum -a 256
} > "$stage/sources.sha256"

# Keep the release independent of the checkout and Cargo registry paths.
flags=(
  "--remap-path-prefix=$(cd core && pwd -P)=/langlottie/core"
  "--remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo"
  "--remap-path-prefix=$CARGO_TARGET_DIR=/target"
)

build() {
  local target=$1 output=$2 library
  local args=("${flags[@]}")
  case "$target" in
    *-apple-darwin)
      library=liblanglottie_core.dylib
      args+=(-C "link-arg=-Wl,-install_name,@rpath/$library")
      ;;
    *-linux-*)
      library=liblanglottie_core.so
      export ZIG_TARGET=$3
      args+=(-C "linker=$PWD/tool/zig_linker.sh")
      ;;
    *-windows-gnullvm)
      library=langlottie_core.dll
      args+=(-C "linker=${target%%-*}-w64-mingw32-clang" -C "link-arg=-Wl,--no-insert-timestamp")
      ;;
  esac
  local IFS=$'\x1f'
  CARGO_ENCODED_RUSTFLAGS="${args[*]}" cargo rustc --manifest-path core/Cargo.toml \
    --locked --release --lib --crate-type cdylib --target "$target"
  cp "$CARGO_TARGET_DIR/$target/release/$library" "$stage/native/$output"
}

build aarch64-apple-darwin          macos_arm64.dylib
build x86_64-apple-darwin           macos_x64.dylib
build aarch64-unknown-linux-gnu     linux_arm64.so   aarch64-linux-gnu.2.17
build x86_64-unknown-linux-gnu      linux_x64.so     x86_64-linux-gnu.2.17
build armv7-unknown-linux-gnueabihf linux_arm.so     arm-linux-gnueabihf.2.17
build riscv64gc-unknown-linux-gnu   linux_riscv64.so riscv64-linux-gnu.2.27
build aarch64-pc-windows-gnullvm    windows_arm64.dll
build x86_64-pc-windows-gnullvm     windows_x64.dll

for library in "$stage"/native/*.dylib; do
  codesign --force --sign - --timestamp=none --identifier com.ventairy.langlottie.core "$library"
  codesign --verify --strict "$library"
done

# Only replace the checked-in set after every target has built successfully.
shasum --quiet -c "$stage/sources.sha256"
mkdir -p native
mv "$stage"/native/* native/
shasum -a 256 native/* >> "$stage/sources.sha256"
mv "$stage/sources.sha256" test/native.sha256
