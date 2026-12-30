#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
unpack() {
  local url=$1 digest=$2 dir=$3
  curl -fsSL --retry 3 "$url" -o "$work/archive.tgz"
  echo "$digest  $work/archive.tgz" | sha256sum -c -
  mkdir -p "$dir"
  tar xzf "$work/archive.tgz" -C "$dir" --strip-components=1
}
reference() {
  local astro=$1 helper=$2
  unpack "https://registry.npmjs.org/astro/-/astro-$astro.tgz" "$3" "$work/$astro"
  unpack "https://registry.npmjs.org/@astrojs/internal-helpers/-/internal-helpers-$helper.tgz" "$4" "$work/$astro/node_modules/@astrojs/internal-helpers"
}
reference 7.3.5 0.11.0 \
  36d8881f2c3413754b39504f12b20c2ee5039c17804743bb2e97dfb360483110 \
  ce698096aeb0cabb6c1588caae841a0a1e8b638e1637d30fe651610eaec75a63
reference 7.4.14 0.13.3 \
  59b720b9f24c350f624d3f6eace87c2856cdd9c66e5d4257f1e6edc7c15abf06 \
  4813583fcc83f1a7372a5902f695b270b183dab869eea0c8a231ccca6faa8724
reference 7.5.2 0.14.1 \
  f6812af3c74644b79925862860b03626e6e5df6302dda3a0f3a1dff90f7892b1 \
  4111b314b7cba132ef57d9e6e72014e34429b63f1e3d51ed67be49c1b961f038
zig build
node tests/compare.mjs ./zig-out/bin/astro-routes "$work"
