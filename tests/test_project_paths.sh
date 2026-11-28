#!/usr/bin/env bash
. "$(dirname "$0")/lib/env.sh" || exit 1
# Project scan never offers a path other than the build output it found: names with a newline
# are skipped, and a trailing space is kept.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/src/a" "$T/src/a
b/node_modules" "$T/src/c /node_modules"
head -c 300000 /dev/zero > "$T/src/a
b/node_modules/x"
head -c 300000 /dev/zero > "$T/src/c /node_modules/x"
echo '{}' > "$T/src/a
b/package.json"; echo '{}' > "$T/src/c /package.json"
fail=0
err=$(cd "$T" && HOME=$T CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -p "$T/src" 2>&1 >/dev/null)
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -p "$T/src" 2>/dev/null | awk -F'\t' '$2=="project"')
[ -z "$err" ] || { echo "FAIL: stderr: $err"; fail=1; }
printf '%s\n' "$tsv" | awk -F'\t' -v t="$T/src/a" '$4==t' | grep -q . && { echo "FAIL: unrelated ~/src/a offered"; fail=1; }
printf '%s\n' "$tsv" | awk -F'\t' '$1 !~ /^[0-9]+$/ || $4==""' | grep -q . && { echo "FAIL: malformed record"; fail=1; }
printf '%s\n' "$tsv" | awk -F'\t' -v t="$T/src/c /node_modules" '$4==t' | grep -q . || { echo "FAIL: trailing-space dir not offered exactly"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
