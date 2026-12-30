#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ln -s "$PWD" "$tmp/astro-routes-zig"
cp -R examples/consumer "$tmp/"
cd "$tmp/consumer"
check() {
  zig build
  ./zig-out/bin/astro-example >actual
  printf '%s\n' "$1" | diff -u - actual
}
want='{"plans":[{"url":"/docs/guide/","file":"guide/index.html"},{"url":"/docs/schema.json","file":"schema.json"}],"conflict":null}'
check "$want"
sed -i 's@/guide@/intro@' main.zig
check "${want//guide/intro}"
sed -i 's@/intro@/guide@' main.zig
check "$want"
echo 'PASS build, renamed input and restoration'
