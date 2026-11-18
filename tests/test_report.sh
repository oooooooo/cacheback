#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
# Report: one line per known cache with its cleanup (rm included), rm hints for old versions,
# and an rm hint for each unlisted ~/.cache child; -t records unchanged.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mk() { mkdir -p "$1"; head -c 2000000 /dev/zero > "$1/a"; }
mk "$T/.npm/_logs"; mk "$T/.npm/_npx"; mk "$T/.npm/_cacache"; mk "$T/.m2/repository"; mk "$T/.local/share/Trash/files"
mk "$T/.cache/uv"; mk "$T/.cache/unknownapp"; mk "$T/.cache/my app"; mk "$T/.cache/a\$(touch PWNED)b"; mk "$T/.cache/q\"x"; mk "$T/.cache/trail "; mk "$T/.cache/we#d"; mk "$T/.cache/it's"; mk "$T/.cache/b\\s&x"
mkdir -p "$T/.local/share/claude/versions" "$T/src/app/node_modules"
touch "$T/.local/share/claude/versions/1.0.0" "$T/.local/share/claude/versions/1.0.1" \
  "$T/.local/share/claude/versions/0.9&x" "$T/.local/share/claude/versions/0.8\\b"
head -c 10000 /dev/zero > "$T/src/app/node_modules/x"
fail=0
check() { printf '%s\n' "$out" | grep -Eq -- "$1" || { echo "FAIL: $2"; fail=1; }; }
out=$(HOME=$T XDG_CACHE_HOME='' CB_OS=linux NO_COLOR=1 PATH=/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1)
check '~/\.npm/_cacache +-> npm cache clean --force$' "tool command not inline"
check '~/\.npm/_npx +-> npm cache npx rm --force$' "npx cache hint is not npm cache npx rm"
check '~/\.npm/_logs +-> rm -rf ~/\.npm/_logs$' "rm command not inline"
check '~/\.m2/repository +-> rm -rf ~/\.m2/repository \(re-downloaded\)$' "rm hint with caveat not shown as-is"
printf '%s\n' "$out" | grep -q 'npm logs' && { echo "FAIL: description still shown"; fail=1; }
check '^ +[0-9.]+[KMG]  ~/\.local/share/claude/versions/1\.0\.0 +-> rm -f ~/\.local/share/claude/versions/1\.0\.0$' "old version row not like Known caches"
check '^  \[old\] Claude Code — keeping: ' "level tag not on the group header"
# Size, path and "->" columns match between Known caches, Other items and Old versions rows.
cols() { printf '%s\n' "$out" | grep -F -- "$1" | head -1 | awk -v p="$1" '{ print index($0, p) "," index($0, "->") }'; }
k=$(cols '~/.npm/_cacache '); o=$(cols '~/.cache/unknownapp '); v=$(cols '~/.local/share/claude/versions/1.0.0 ')
[ "$k" = "$o" ] && [ "$k" = "$v" ] || { echo "FAIL: columns differ: known=$k other=$o old=$v"; fail=1; }
other=$(printf '%s\n' "$out" | sed -n '/^=== Other items in ~\/.cache/,/^$/p')
printf '%s\n' "$other" | grep -Eq '~/\.cache/unknownapp +-> rm -rf ~/\.cache/unknownapp$' || { echo "FAIL: other item lacks rm"; fail=1; }
# Pasting a printed command must target exactly that path in bash and in zsh with extended globs.
names=$(printf '%s\n' "$T/.cache/my app" "$T/.cache/a\$(touch PWNED)b" "$T/.cache/q\"x" "$T/.cache/we#d" "$T/.cache/it's" \
  "$T/.cache/b\\s&x" "$T/.local/share/claude/versions/0.9&x" "$T/.local/share/claude/versions/0.8\\b")
while IFS= read -r want; do
  name=${want##*/}
  line=$(printf '%s\n' "$out" | grep -F -- "-> rm " | grep -F -- "${want#"$T"/}" | head -1)
  args=${line#*-> rm -f }; args=${args#*-> rm -rf }
  [ -n "$line" ] || { echo "FAIL: no rm line for: $name"; fail=1; continue; }
  for sh in "bash --norc -c" "zsh -f -c"; do
    got=$(cd "$T" && HOME=$T $sh "setopt extendedglob 2>/dev/null; printf '%s\n' $args" 2>&1)
    [ "$got" = "$want" ] || { echo "FAIL: ${sh%% *} reads '$args' as '$got' (want '$name')"; fail=1; }
  done
done <<< "$names"
[ -e "$T/PWNED" ] && { echo "FAIL: command substitution ran"; fail=1; }
# du output is read line by line, which strips a trailing space; never print rm for a different path.
printf '%s\n' "$other" | grep -q 'trail' && { echo "FAIL: rm shown for a mangled path"; fail=1; }
printf '%s\n' "$other" | grep -q '~/\.cache/uv ' && { echo "FAIL: other items repeat a known cache"; fail=1; }
all=$(HOME=$T XDG_CACHE_HOME='' CB_OS=linux PATH=/usr/bin:/bin "$CB" -t -m 1 -p "$T/src")
printf '%s\n' "$out" | grep -Fq "$T" && { echo "FAIL: \$HOME not shown as ~"; fail=1; }
recs=$(printf '%s\n' "$all" | cut -f2,3)
printf '%s\n' "$all" | cut -f2-4 | grep -qx "cache	cmd	npm cache npx rm --force" || { echo "FAIL: -t lacks npm cache npx rm --force"; fail=1; }
for want in "cache	rm" "cache	rmc" "old	rm" "project	rm"; do
  printf '%s\n' "$recs" | grep -qx "$want" || { echo "FAIL: -t lacks record: $want"; fail=1; }
done
[ $fail -eq 0 ] && echo PASS
exit $fail
