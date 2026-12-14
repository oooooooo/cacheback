#!/usr/bin/env bash
. "$(dirname "$0")/lib/env.sh" || exit 1
# -p never offers a build output that git tracks a file in: a vendored node_modules or Pods
# (maybe with local edits) is not re-downloaded. Without git, nothing inside a repository is
# offered (it cannot be checked), and the report says why.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
command -v git >/dev/null || { echo "SKIP: git not found"; exit 77; }
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
f() { mkdir -p "${1%/*}"; head -c "${2:-300000}" /dev/zero > "$1"; }
G() { git -C "$1" -c init.defaultBranch=main "${@:2}" >/dev/null 2>&1; }
H=$T/home; S=$H/src; fail=0
# A repository with a vendored node_modules and Pods, and one with ignored ones.
f "$S/vend/package.json" 2; f "$S/vend/node_modules/x/index.js"; f "$S/vend/ios/Podfile" 2; f "$S/vend/ios/Pods/A/a.m"
G "$S/vend" init; G "$S/vend" add -f node_modules/x/index.js ios/Pods/A/a.m
f "$S/ign/package.json" 2; f "$S/ign/node_modules/x/index.js"; f "$S/ign/ios/Podfile" 2; f "$S/ign/ios/Pods/A/a.m"
printf 'node_modules/\nPods/\n' > "$S/ign/.gitignore"; G "$S/ign" init; G "$S/ign" add .gitignore package.json
# A project in no repository.
f "$S/plain/package.json" 2; f "$S/plain/node_modules/x/index.js"
# A repository git cannot read: it cannot be checked, so not offered. An empty .git (no HEAD) is
# no repository for git either, so a project below one is offered.
f "$S/broken/package.json" 2; f "$S/broken/node_modules/x/index.js"; mkdir -p "$S/broken/.git"; echo junk > "$S/broken/.git/HEAD"
mkdir -p "$S/e/.git"; f "$S/e/app/package.json" 2; f "$S/e/app/node_modules/x/index.js"
# GIT_DIR names another repository: it must not decide (that repository tracks nothing here).
f "$T/other/a" 2; G "$T/other" init
targets() { (cd "$H" && HOME=$H CB_OS=linux PATH=$1 GIT_DIR=$T/other/.git "$CB" -t -p "$S" 2>"$T/err" |
  awk -F'\t' '$2=="project"{print $4}'); }
want() { printf '%s\n' "$got" | grep -qxF -- "$2" || { echo "FAIL: $1: not offered: $2"; fail=1; }; }
never() { printf '%s\n' "$got" | grep -qxF -- "$2" && { echo "FAIL: $1: offered: $2"; fail=1; }; }

got=$(targets "$ND:/usr/bin:/bin")
never git "$S/vend/node_modules"; never git "$S/vend/ios/Pods"
want git "$S/ign/node_modules"; want git "$S/ign/ios/Pods"; want git "$S/plain/node_modules"
never git "$S/broken/node_modules"; want git "$S/e/app/node_modules"

# The same tree on a PATH without git.
P=$T/nogit; mkdir -p "$P"
for x in /usr/bin/* /bin/*; do n=${x##*/}; [ "$n" = git ] || [ -e "$P/$n" ] || ln -s "$x" "$P/$n"; done
got=$(targets "$ND:$P")
never nogit "$S/vend/node_modules"; never nogit "$S/ign/node_modules"; never nogit "$S/ign/ios/Pods"
want nogit "$S/plain/node_modules"
grep -q 'no git command' "$T/err" || { echo "FAIL: nogit: no note on stderr: $(cat "$T/err")"; fail=1; }
out=$(cd "$H" && HOME=$H CB_OS=linux NO_COLOR=1 PATH=$ND:$P "$CB" -n -q -p "$S" 2>&1)
printf '%s\n' "$out" | grep -q 'no git command' || { echo "FAIL: nogit: report has no note"; fail=1; }

[ $fail -eq 0 ] && echo "PASS: build outputs that git tracks are never offered"
exit $fail
