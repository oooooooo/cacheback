#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
. "$(dirname "$0")/lib/env.sh" || exit 1
# Project rows use the same columns as Known caches; "->" is followed by a runnable command only.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/.npm/_cacache" "$T/src/app/node_modules"
head -c 2000000 /dev/zero > "$T/.npm/_cacache/a"; head -c 10000 /dev/zero > "$T/src/app/node_modules/x"; echo "{}" > "$T/src/app/package.json"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1)
fail=0
cols() { printf '%s\n' "$out" | grep -F -- "$1" | head -1 | awk -v p="$1" '{ print index($0, p) "," index($0, "->") }'; }
k=$(cols '~/.npm/_cacache ')
p=$(cols '~/src/app/node_modules, modified ')
[ -n "$k" ] && [ "$p" = "$k" ] || { echo "FAIL: columns of the project row = $p, known = $k"; fail=1; }
printf '%s\n' "$out" | grep -Eq '~/src/app/node_modules, modified [0-9-]+ +-> rm -rf ~/src/app/node_modules  \(.*install\)$' || { echo "FAIL: project row"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
