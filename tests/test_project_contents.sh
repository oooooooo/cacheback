#!/usr/bin/env bash
. "$(dirname "$0")/lib/env.sh" || exit 1
# -p judges a build output by what it holds too, not only by its name and neighbors:
# - a repository inside it (a dependency cloned into node_modules to patch it) is hand work;
# - a tool dir inside it (NVM_DIR=~/app/target/toolchain) is installed tools;
# - Cargo writes CACHEDIR.TAG into its target dir: a target next to Cargo.toml without one is
#   not Cargo's (target-dir moved it elsewhere) and may hold anything.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
f() { mkdir -p "${1%/*}"; head -c "${2:-300000}" /dev/zero > "$1"; }
tag() { printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$1/CACHEDIR.TAG"; }
H=$T/home; S=$H/src; fail=0
for v in git hg svn jj; do
  f "$S/$v/package.json" 2; f "$S/$v/node_modules/lib/index.js"; mkdir -p "$S/$v/node_modules/lib/.$v"
done
: > "$S/git/node_modules/lib/.git/HEAD"
f "$S/plain/package.json" 2; f "$S/plain/node_modules/lib/index.js"
f "$S/tool/Cargo.toml" 2; f "$S/tool/target/toolchain/versions/node/v1/bin/node"; tag "$S/tool/target"
f "$S/moved/Cargo.toml" 2; f "$S/moved/target/roadmap.md"
f "$S/rust/Cargo.toml" 2; f "$S/rust/target/debug/app"; tag "$S/rust/target"
got=$(cd "$H" && HOME=$H CB_OS=linux NVM_DIR=$S/tool/target/toolchain PATH=$ND:/usr/bin:/bin "$CB" -t -p "$S" 2>/dev/null |
  awk -F'\t' '$2=="project"{print $4}')
never() { printf '%s\n' "$got" | grep -qxF -- "$1" && { echo "FAIL: offered: $1 ($2)"; fail=1; }; }
want() { printf '%s\n' "$got" | grep -qxF -- "$1" || { echo "FAIL: not offered: $1 ($2)"; fail=1; }; }
for v in git hg svn jj; do never "$S/$v/node_modules" "a .$v repository inside"; done
want "$S/plain/node_modules" "no repository inside"
never "$S/tool/target" "NVM_DIR inside"
never "$S/moved/target" "next to Cargo.toml without CACHEDIR.TAG"
want "$S/rust/target" "Cargo's, tagged"
# A project outside the home dir is listed, but with no rm to paste (nothing outside is deleted).
O=$T/outside; f "$O/p/package.json" 2; f "$O/p/node_modules/a"
out=$(cd "$H" && HOME=$H CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -p "$O" 2>&1)
line=$(printf '%s\n' "$out" | grep -F "$O/p/node_modules")
[ -n "$line" ] || { echo "FAIL: outside project not listed"; fail=1; }
case $line in *"rm -rf"*) echo "FAIL: outside project prints rm: $line"; fail=1 ;; esac
[ $fail -eq 0 ] && echo "PASS: build outputs holding repositories, tools or no Cargo tag are not offered"
exit $fail
