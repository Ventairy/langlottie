#!/usr/bin/env bash
set -euo pipefail

mise exec -- rustup target add aarch64-apple-darwin x86_64-apple-darwin \
  aarch64-unknown-linux-gnu x86_64-unknown-linux-gnu \
  armv7-unknown-linux-gnueabihf riscv64gc-unknown-linux-gnu \
  aarch64-pc-windows-gnullvm x86_64-pc-windows-gnullvm

install_archive() {
  local name=$1 url=$2 checksum=$3
  local dest="$RUNNER_TEMP/$name"
  mkdir -p "$dest"
  curl --fail --location --retry 3 --output "$dest.tar.xz" "$url"
  echo "$checksum  $dest.tar.xz" | shasum -a 256 --check
  tar -xJf "$dest.tar.xz" -C "$dest" --strip-components=1
}

install_archive zig https://ziglang.org/download/0.15.2/zig-aarch64-macos-0.15.2.tar.xz \
  3cc2bab367e185cdfb27501c4b30b1b0653c28d9f73df8dc91488e66ece5fa6b
install_archive mingw https://github.com/mstorsjo/llvm-mingw/releases/download/20261215/llvm-mingw-20261215-ucrt-macos-universal.tar.xz \
  b4351e7d29b9b0a706802a29e9006b0c617e06608d8d781d521d463c783bf46c

printf '%s\n' "$RUNNER_TEMP/zig" "$RUNNER_TEMP/mingw/bin" >> "$GITHUB_PATH"
