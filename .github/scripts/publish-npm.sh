#!/usr/bin/env bash
set -euo pipefail

# Publish the compiler first. A retry can skip only an identical, immutable version.
for package in langlottie astrolottie; do
  archive="$package-$VERSION.tgz"
  expected="sha512-$(openssl dgst -sha512 -binary "$archive" | openssl base64 -A)"
  endpoint="https://registry.npmjs.org/$package/$VERSION"
  status=$(curl -sS -o /dev/null -w '%{http_code}' "$endpoint")
  case "$status" in
    200) echo "Checking the existing $package@$VERSION publication" ;;
    404) npm publish "$archive" --access public --provenance ;;
    *) echo "npm registry returned $status for $package" >&2; exit 1 ;;
  esac
  curl -fsS --retry 6 --retry-all-errors "$endpoint" |
    jq -e --arg expected "$expected" '.dist.integrity == $expected'
done
