#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
. "$(dirname "$0")/lib/env.sh" || exit 1
# "Other items" (children of the cache dir that cacheback does not know) are shown, never offered:
# ~/.cache/R holds what renv projects link to, ~/.cache/coursier installed JDKs. Only a child
# that marks itself a cache (CACHEDIR.TAG) is offered, as review. The cache dir itself must be a
# cache dir: XDG_CACHE_HOME naming user data, or ~/.cache a link to ~, is not broken down, and
# ~/.cache linked to ~/Library/Caches on macOS is listed once.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
mk() { mkdir -p "$1"; head -c 1100000 /dev/zero > "$1/a"; }
tag() { printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$1/CACHEDIR.TAG"; }
fail=0
recs() { (cd "$H" && env HOME="$H" PATH="$ND:/usr/bin:/bin" "$@" "$CB" -t -m 1 2>/dev/null) | cut -f2-4; }
rep() { (cd "$H" && env HOME="$H" NO_COLOR=1 PATH="$ND:/usr/bin:/bin" "$@" "$CB" -n -q -m 1 2>&1); }
bad() { echo "FAIL: $*"; fail=1; }

H=$T/a; for d in R coursier/jvm Cypress; do mk "$H/.cache/$d"; done; mk "$H/.cache/tagged"; tag "$H/.cache/tagged"
r=$(recs CB_OS=linux)
for d in R coursier Cypress; do printf '%s\n' "$r" | grep -qF "/.cache/$d" && bad "untagged ~/.cache/$d offered"; done
printf '%s\n' "$r" | grep -qxF "review	delete	$H/.cache/tagged" || bad "tagged child not offered as review: $r"
o=$(rep CB_OS=linux)
printf '%s\n' "$o" | grep -F '~/.cache/R ' | grep -q 'rm -rf' && bad "untagged row prints rm: $(printf '%s\n' "$o" | grep -F '~/.cache/R ')"
printf '%s\n' "$o" | grep -F '~/.cache/R ' | grep -q 'not a known cache' || bad "untagged row has no note"
printf '%s\n' "$o" | grep -F '~/.cache/tagged ' | grep -qF 'rm -rf ~/.cache/tagged ' || bad "tagged row has no rm"

for x in Documents .local .config Desktop/c; do
  H=$T/x; rm -rf "$H"; mk "$H/Documents/report"; mk "$H/.local/share/keyrings"; mk "$H/.config/app"; mk "$H/Desktop/c/d"
  tag "$H/Documents/report"; tag "$H/.local/share"; tag "$H/.config/app"; tag "$H/Desktop/c/d"
  r=$(recs CB_OS=linux XDG_CACHE_HOME="$H/$x")
  printf '%s\n' "$r" | grep -q review && bad "XDG_CACHE_HOME=~/$x: offered: $r"
  rep CB_OS=linux XDG_CACHE_HOME="$H/$x" | grep -q 'XDG_CACHE_HOME .* is ignored' || bad "XDG_CACHE_HOME=~/$x: no note"
done

H=$T/l; mk "$H/Documents/report"; tag "$H/Documents/report"; ln -s . "$H/.cache"
r=$(recs CB_OS=linux); printf '%s\n' "$r" | grep -q review && bad "~/.cache -> ~: offered: $r"
rep CB_OS=linux | grep -q 'Other items in ~/.cache' && bad "~/.cache -> ~: broken down"

H=$T/m; mk "$H/Library/Caches/JetBrains/I/LocalHistory"; mk "$H/Library/Caches/t"; tag "$H/Library/Caches/t"; ln -s Library/Caches "$H/.cache"
r=$(recs CB_OS=mac)
printf '%s\n' "$r" | grep -qi jetbrains && bad "mac ~/.cache -> ~/Library/Caches: JetBrains offered: $r"
[ "$(printf '%s\n' "$r" | grep -c '/t$')" -eq 1 ] || bad "mac ~/.cache -> ~/Library/Caches: tagged dir not offered once: $r"

[ $fail -eq 0 ] && echo "PASS: other items are shown, only tagged caches are offered, as review"
exit $fail
