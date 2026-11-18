#!/usr/bin/env bash
# Hints and -t commands stay exact for hostile version/tool names: placeholders are substituted
# once, names never inject commands, and every -t record keeps exactly 5 tab-separated fields.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
I=$T/.asdf/installs
ver="1;touch PWN1'"
mkdir -p "$I/nodejs/$ver" "$I/nodejs/9.0" "$I/nodejs/1	z" \
         "$I/x@N@/\$'1	;touch PWN2;'" "$I/x@N@/9.0" \
         "$I/a	b/1.0" "$I/a	b/9.0"
fail=0
stub='asdf() { printf "%s\n" "$@"; }; '
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=/usr/bin:/bin "$CB" -t)
bad=$(printf '%s\n' "$tsv" | awk -F'\t' 'NF!=5' | head -3)
[ -z "$bad" ] || { echo "FAIL: -t record without 5 fields: $bad"; fail=1; }
want=$(printf '%s\n' uninstall nodejs "$ver")
cmdline=$(printf '%s\n' "$tsv" | awk -F'\t' '$3=="cmd" && $4 ~ /^asdf uninstall nodejs /{print $4}')
got=$(cd "$T" && HOME=$T bash --norc -c "$stub$cmdline" 2>&1)
[ "$got" = "$want" ] || { echo "FAIL: -t nodejs command runs as: $got"; fail=1; }
# Run every asdf record; each must pass exactly 3 arguments naming a real install dir.
while IFS= read -r c; do
  [ -n "$c" ] || continue
  got=$(cd "$T" && HOME=$T bash --norc -c "$stub$c" 2>&1)
  n=$(printf '%s\n' "$got" | wc -l)
  t2=$(printf '%s\n' "$got" | sed -n 2p); v2=$(printf '%s\n' "$got" | sed -n 3p)
  [ "$n" -eq 3 ] && [ -d "$I/$t2/$v2" ] || { echo "FAIL: -t record runs as: $got"; fail=1; }
done <<< "$(printf '%s\n' "$tsv" | awk -F'\t' '$3=="cmd" && $4 ~ /^asdf /{print $4}')"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=/usr/bin:/bin "$CB" -q 2>&1)
hint=$(printf '%s\n' "$out" | grep -o -- "-> asdf uninstall nodejs .1;touch.*" | head -1); hint=${hint#-> }
got=$(cd "$T" && HOME=$T bash --norc -c "$stub$hint" 2>&1)
[ "$got" = "$want" ] || { echo "FAIL: printed nodejs hint runs as: $got"; fail=1; }
# sdkmanager takes "category;version" as one argument.
mkdir -p "$T/Android/Sdk/build-tools/34 x" "$T/Android/Sdk/build-tools/35.0"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=/usr/bin:/bin "$CB" -q 2>&1)
hint=$(printf '%s\n' "$out" | grep -o -- "-> sdkmanager .*" | head -1); hint=${hint#-> }
got=$(cd "$T" && HOME=$T bash --norc -c 'sdkmanager() { printf "%s\n" "$@"; }; '"$hint" 2>&1)
[ "$got" = "$(printf '%s\n' --uninstall 'build-tools;34 x')" ] || { echo "FAIL: sdkmanager hint runs as: $got"; fail=1; }
for f in "$T"/PWN*; do [ -e "$f" ] && { echo "FAIL: a name ran a command"; fail=1; }; done
[ $fail -eq 0 ] && echo PASS
exit $fail
