#!/usr/bin/env bash
set -euo pipefail
bin=$1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
valid='[{"pathname":"/404"}]'
out='{"plans":[{"url":"/404/","file":"404.html"}],"conflict":null}'
{
  echo header
  printf '%s\n' '[{"pathname":"/x"},{"pathname":"/x/"}]' \
    '[{"pathname":"/bad?query"}]' \
    '[{"pathname":"/api","type":"endpoint"},{"pathname":"/api/v1"}]' \
    "$valid" | "$bin"
  printf '%s' "$valid" | "$bin"
} >"$tmp/out"
printf '%s\n' 'header' \
  '{"plans":[{"url":"/x/","file":"x/index.html"},{"url":"/x/","file":"x/index.html"}],"conflict":{"earlier":0,"later":1,"kind":"duplicate"}}' \
  '{"error":"InvalidPath","index":0}' \
  '{"plans":[{"url":"/api","file":"api"},{"url":"/api/v1/","file":"api/v1/index.html"}],"conflict":{"earlier":0,"later":1,"kind":"file_as_directory"}}' \
  "$out" "$out" | diff -u - "$tmp/out"
printf '%s\n' '{' "$valid" | "$bin" >"$tmp/out"
grep -Eq '^\{"error":"[A-Za-z]+"\}$' "$tmp/out"
tail -1 "$tmp/out" | grep -Fx "$out"
printf '%1048576s\n' "$valid" | "$bin" >"$tmp/out"
grep -Fx "$out" "$tmp/out"
if printf '%1048577s\n' "$valid" | "$bin" >"$tmp/out" 2>"$tmp/err"; then
  echo 'oversized input accepted' >&2
  exit 1
fi
test ! -s "$tmp/out"
grep -q StreamTooLong "$tmp/err"
for n in 4096 4097; do
  awk -v n="$n" 'BEGIN {printf "["; for (i=0;i<n;i++) printf "%s{\"pathname\":\"/%d\"}", (i ? "," : ""), i; print "]"}' | "$bin" >"$tmp/$n"
done
grep -Fq '"file":"4095/index.html"}],"conflict":null}' "$tmp/4096"
grep -Fx '{"error":"TooManyRoutes"}' "$tmp/4097"
echo 'PASS output conflicts, input recovery, final line, 4096 routes and 1 MiB limit'

"$bin" >"$tmp/observed" <<'DATA'
[{"pathname":"/404"},{"pathname":"/404/"}]
[{"pathname":"/x","format":1}]
[{"pathname":"/x","format":"preserve"}]
[{"pathname":"/api"},{"pathname":"/bad?query"}]
[{"pathname":"/api","type":1}]
[{"pathname":"/api","isIndex":0}]
[]
DATA
diff -u - "$tmp/observed" <<'DATA'
{"plans":[{"url":"/404/","file":"404.html"},{"url":"/404/","file":"404/index.html"}],"conflict":{"earlier":0,"later":1,"kind":"duplicate_url"}}
{"error":"ExpectedString","index":0}
{"error":"MissingIndex","index":0}
{"error":"InvalidPath","index":1}
{"error":"ExpectedString","index":0}
{"error":"ExpectedBoolean","index":0}
{"plans":[],"conflict":null}
DATA
echo 'PASS shared URLs, indexed errors, option types, missing index flag and recovery'
