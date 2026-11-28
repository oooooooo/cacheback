#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
. "$(dirname "$0")/lib/env.sh" || exit 1
# The "Largest directories" header is printed above its entries even with more than 20 dirs.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for i in $(seq 1 25); do mkdir -p "$T/.local/share/d$i"; head -c $((i * 10000)) /dev/zero > "$T/.local/share/d$i/a"; done
out=$(HOME=$T XDG_CACHE_HOME='' CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" 2>&1)
sec=$(printf '%s\n' "$out" | grep -A1 '^=== Largest directories in ~/.local/share and ~/.config (top 20) ===$')
if printf '%s\n' "$sec" | sed -n 2p | grep -q '~/.local/share/d25$'; then echo PASS; else echo "FAIL: header missing or not above the largest entry"; exit 1; fi
