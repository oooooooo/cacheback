#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
# Count lines (Homebrew) and project rows use the same columns as Known caches; the level shows
# in the size column when there is no size; "->" is followed by a runnable command only.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/.npm/_cacache" "$T/src/app/node_modules"
head -c 2000000 /dev/zero > "$T/.npm/_cacache/a"; head -c 10000 /dev/zero > "$T/src/app/node_modules/x"
cat > "$T/bin/brew" <<'B'
#!/bin/sh
case "$1 $2" in
  "cleanup -n") echo "Would remove: /x/a"; echo "Would remove: /x/b" ;;
  "autoremove -n") echo "==> Would autoremove 3 unneeded formulae:" ;;
esac
B
chmod +x "$T/bin/brew"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$T/bin:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1)
fail=0
cols() { printf '%s\n' "$out" | grep -F -- "$1" | head -1 | awk -v p="$1" '{ print index($0, p) "," index($0, "->") }'; }
k=$(cols '~/.npm/_cacache ')
for t in 'Homebrew: 2 outdated' 'Homebrew: 3 unneeded' '~/src/app/node_modules '; do
  [ "$(cols "$t")" = "$k" ] || { echo "FAIL: columns of '$t' = $(cols "$t"), known = $k"; fail=1; }
done
printf '%s\n' "$out" | grep -Eq '^   \[old\]  Homebrew: 2 outdated .* -> brew cleanup  \(preview: brew cleanup -n\)$' || { echo "FAIL: brew cleanup row"; fail=1; }
printf '%s\n' "$out" | grep -Eq '^\[review\]  Homebrew: 3 unneeded .* -> brew autoremove$' || { echo "FAIL: brew autoremove row"; fail=1; }
printf '%s\n' "$out" | grep -Eq '~/src/app/node_modules +-> rm -rf ~/src/app/node_modules  \(.*install\)$' || { echo "FAIL: project row"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
