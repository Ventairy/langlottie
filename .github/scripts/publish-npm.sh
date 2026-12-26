#!/usr/bin/env bash
set -euo pipefail

# Publish the compiler first. A retry can skip only an identical, immutable version.
for package in langlottie @ventairy/astrolottie; do
  filename=${package#@}
  archive="${filename/\//-}-$VERSION.tgz"
  expected="sha512-$(openssl dgst -sha512 -binary "$archive" | openssl base64 -A)"
  endpoint="https://registry.npmjs.org/${package/\//%2f}/$VERSION"
  status=$(curl -sS -o /dev/null -w '%{http_code}' "$endpoint")
  case "$status" in
    200) echo "Checking the existing $package@$VERSION publication" ;;
    404) npm publish "$archive" --access public --provenance ;;
    *) echo "npm registry returned $status for $package" >&2; exit 1 ;;
  esac
  # An accepted upload can remain unavailable while npm checks the package.
  curl -fsS --retry 30 --retry-delay 10 --retry-max-time 300 --retry-all-errors "$endpoint" |
    jq -e --arg expected "$expected" '.dist.integrity == $expected'
done
