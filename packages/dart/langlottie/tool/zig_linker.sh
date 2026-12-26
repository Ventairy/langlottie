#!/usr/bin/env bash
set -euo pipefail

# rustc supplies this GCC driver switch on arm64. Zig's cc driver rejects it.
args=()
for arg in "$@"; do
  if [[ "$arg" != -mfix-cortex-a53-843419 ]]; then
    args+=("$arg")
  fi
done
exec zig cc -target "$ZIG_TARGET" "${args[@]}"
