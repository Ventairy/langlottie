#!/usr/bin/env bash
# Check the files that will actually be installed, including pnpm's workspace resolution.
set -euo pipefail
version=$(jq -er '."."' .release-please-manifest.json)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
if [[ $# -gt 0 ]]; then
  test "$1" = "v$version"
fi
test "$(awk '/^version:/{print $2}' packages/dart/langlottie/pubspec.yaml)" = "$version"

for package in langlottie @ventairy/astrolottie; do
  filename=${package#@}
  archive="packages/typescript/dist/${filename/\//-}-$version.tgz"
  tar -xOf "$archive" package/package.json | jq -e --arg name "$package" --arg version "$version" '
    .name == $name and .version == $version and
    (if $name == "@ventairy/astrolottie" then .dependencies.langlottie == ("^" + $version) else true end)
  '
done
tar -tzf "packages/typescript/dist/langlottie-$version.tgz" | grep -Fx 'package/dist/core.wasm'
(cd packages/dart/langlottie && shasum -a 256 --check test/native.sha256)
