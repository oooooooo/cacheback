#!/usr/bin/env bash
# An editor extensions dir matched by both the ~/.*/extensions glob and an explicit entry is scanned once.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
E=$T/.cursor-server/extensions
mkdir -p "$E/pub.ext-1.0.0" "$E/pub.ext-1.0.1"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=/usr/bin:/bin "$CB" -q 2>&1)
n=$(printf '%s\n' "$out" | grep -c -- '-> rm -rf ~/.cursor-server/extensions/pub.ext-1.0.0$')
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=/usr/bin:/bin "$CB" -t | grep -c 'pub.ext-1.0.0')
if [ "$n" -eq 1 ] && [ "$tsv" -eq 1 ]; then echo PASS; else echo "FAIL: listed $n times in report, $tsv in -t"; exit 1; fi
