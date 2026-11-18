#!/usr/bin/env bash
# An entry name with a newline must not displace the real newest version from the keep list.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
D=$T/.gradle/wrapper/dists
mkdir -p "$D/gradle-7.0" "$D/gradle-8.0" "$D/zz
gradle-9.9"
fail=0
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=/usr/bin:/bin "$CB" -t)
printf '%s\n' "$tsv" | grep -q 'gradle-8.0' && { echo "FAIL: newest gradle-8.0 offered for deletion"; fail=1; }
printf '%s\n' "$tsv" | grep -q 'gradle-9.9' && { echo "FAIL: nonexistent path offered for deletion"; fail=1; }
printf '%s\n' "$tsv" | grep -q 'gradle-7.0' || { echo "FAIL: old gradle-7.0 not offered"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
