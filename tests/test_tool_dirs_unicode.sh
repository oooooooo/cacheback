#!/usr/bin/env bash
. "$(dirname "$0")/lib/env.sh" || exit 1
# A tool dir named in a tool variable with another Unicode spelling than the disk's (NFC typed,
# NFD on disk; or another non-ASCII case) is still a tool dir: -p offers nothing in it. Case
# folding is ASCII only (LC_ALL=C), so this needs a filesystem that treats both spellings as one
# name (APFS, HFS+). Elsewhere the two spellings are two names and the test is skipped.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
H=$T/home; mkdir -p "$H/src"
f() { mkdir -p "${1%/*}"; head -c "${2:-300000}" /dev/zero > "$1"; }
fail=0; ran=0
# disk spelling | variable spelling | what differs
for pair in $'U\xcc\x88|\xc3\x9c|NFD on disk, NFC in the variable' \
            $'\xc3\xa9|\xc3\x89|another case (e acute)'; do
  IFS='|' read -r disk var what <<< "$pair"
  rm -rf "$H/tools"; mkdir -p "$H/tools/$disk"
  [ -d "$H/tools/$var" ] || { echo "skip: $what: the filesystem tells the spellings apart"; continue; }
  ran=1
  f "$H/tools/$disk/proj/package.json" 2; f "$H/tools/$disk/proj/node_modules/a"
  f "$H/src/app/package.json" 2; f "$H/src/app/node_modules/a"
  out=$(cd "$H" && HOME=$H NVM_DIR=$H/tools/$var PATH=$ND:/usr/bin:/bin "$CB" -t -p "$H" 2>&1)
  got=$(printf '%s\n' "$out" | awk -F'\t' '$2=="project"{print $4}')
  printf '%s\n' "$got" | grep -q '/tools/' && { echo "FAIL: $what: a tool dir is offered: $(printf '%s\n' "$got" | grep '/tools/')"; fail=1; }
  printf '%s\n' "$got" | grep -qxF "$H/src/app/node_modules" || { echo "FAIL: $what: the project is not offered"; fail=1; }
done
[ $ran -eq 1 ] || exit 77
[ $fail -eq 0 ] && echo "PASS: tool dirs match whatever Unicode spelling names them"
exit $fail
