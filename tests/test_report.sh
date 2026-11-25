#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Report: one line per known cache with its cleanup (rm included), and an rm hint for each
# unlisted ~/.cache child; -t records unchanged.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mk() { mkdir -p "$1"; head -c 2000000 /dev/zero > "$1/a"; }
mk "$T/.npm/_logs"; mk "$T/.npm/_npx"; mk "$T/.npm/_cacache"; mk "$T/.m2/repository"; mk "$T/.local/share/Trash/files"
mk "$T/.cache/uv"; mk "$T/.cache/unknownapp"; mk "$T/.cache/my app"; mk "$T/.cache/a\$(touch PWNED)b"; mk "$T/.cache/q\"x"; mk "$T/.cache/trail "; mk "$T/.cache/we#d"; mk "$T/.cache/it's"; mk "$T/.cache/b\\s&x"
mkdir -p "$T/src/app/node_modules"
head -c 10000 /dev/zero > "$T/src/app/node_modules/x"; echo "{}" > "$T/src/app/package.json"
fail=0
check() { printf '%s\n' "$out" | grep -Eq -- "$1" || { echo "FAIL: $2"; fail=1; }; }
out=$(HOME=$T XDG_CACHE_HOME='' CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1)
check '~/\.npm/_cacache +-> npm cache clean --force$' "tool command not inline"
check '~/\.npm/_npx +-> npm cache npx rm --force$' "npx cache hint is not npm cache npx rm"
check '~/\.npm/_logs +-> rm -rf ~/\.npm/_logs$' "rm command not inline"
check '~/\.m2/repository +-> rm -rf ~/\.m2/repository \(re-downloaded\)$' "rm hint with caveat not shown as-is"
printf '%s\n' "$out" | grep -q 'npm logs' && { echo "FAIL: description still shown"; fail=1; }
# Size, path and "->" columns match between Known caches and Other items rows.
cols() { printf '%s\n' "$out" | grep -F -- "$1" | head -1 | awk -v p="$1" '{ print index($0, p) "," index($0, "->") }'; }
k=$(cols '~/.npm/_cacache '); o=$(cols '~/.cache/unknownapp ')
[ -n "$k" ] && [ "$k" = "$o" ] || { echo "FAIL: columns differ: known=$k other=$o"; fail=1; }
other=$(printf '%s\n' "$out" | sed -n '/^=== Other items in ~\/.cache/,/^$/p')
printf '%s\n' "$other" | grep -Eq '~/\.cache/unknownapp +-> rm -rf ~/\.cache/unknownapp$' || { echo "FAIL: other item lacks rm"; fail=1; }
# Pasting a printed command must target exactly that path in bash and in zsh with extended globs.
names=$(printf '%s\n' "$T/.cache/trail " "$T/.cache/my app" "$T/.cache/a\$(touch PWNED)b" "$T/.cache/q\"x" "$T/.cache/we#d" "$T/.cache/it's" \
  "$T/.cache/b\\s&x")
while IFS= read -r want; do
  name=${want##*/}
  line=$(printf '%s\n' "$out" | grep -F -- "-> rm " | grep -F -- "${want#"$T"/}" | head -1)
  args=${line#*-> rm -rf }
  [ -n "$line" ] || { echo "FAIL: no rm line for: $name"; fail=1; continue; }
  for sh in "bash --norc -c" "zsh -f -c"; do
    got=$(cd "$T" && HOME=$T $sh "setopt extendedglob 2>/dev/null; printf '%s\n' $args" 2>&1)
    [ "$got" = "$want" ] || { echo "FAIL: ${sh%% *} reads '$args' as '$got' (want '$name')"; fail=1; }
  done
done <<< "$names"
[ -e "$T/PWNED" ] && { echo "FAIL: command substitution ran"; fail=1; }
printf '%s\n' "$other" | grep -q '~/\.cache/uv ' && { echo "FAIL: other items repeat a known cache"; fail=1; }
all=$(HOME=$T XDG_CACHE_HOME='' CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -m 1 -p "$T/src")
printf '%s\n' "$out" | grep -Fq "$T" && { echo "FAIL: \$HOME not shown as ~"; fail=1; }
recs=$(printf '%s\n' "$all" | cut -f2,3)
printf '%s\n' "$all" | cut -f2-4 | grep -qx "cache	run	npm cache npx rm --force" || { echo "FAIL: -t lacks npm cache npx rm --force"; fail=1; }
for want in "cache	delete" "cache	empty" "project	delete"; do
  printf '%s\n' "$recs" | grep -qx "$want" || { echo "FAIL: -t lacks record: $want"; fail=1; }
done
# Only the levels and actions the README explains: a test that filters by action cannot pass on none.
odd=$(printf '%s\n' "$recs" | grep -vxE '(cache|review|project)	(delete|empty|run)')
[ -z "$odd" ] || { echo "FAIL: -t has levels or actions that the README does not explain: $odd"; fail=1; }
readme=$(cat "$(dirname "$0")/../README.md")
for want in '`delete` deletes' '`empty` deletes' '`run` runs' '`cache` is' '`review` means' '`project` is'; do
  printf '%s\n' "$readme" | grep -qF -- "$want" || { echo "FAIL: README lacks: $want"; fail=1; }
done
# -h is for running cacheback: -t output is for scripts and tests, so it is not listed there,
# and neither are its columns.
help=$("$CB" -h)
for want in "cacheback -p ~/src" "cacheback -n" "cacheback -q" "cacheback -m 500"; do
  printf '%s\n' "$help" | grep -qF -- "$want" || { echo "FAIL: -h lacks: $want"; fail=1; }
done
printf '%s\n' "$help" | grep -Eq -- 'cacheback -t|SIZE_KB|LEVEL|ACTION|TARGET|LABEL' && { echo "FAIL: -h lists -t or its columns"; fail=1; }
# -h is the options, in letter order, and where the details are; README holds the rest.
opts=$(printf '%s\n' "$help" | grep -oE '^  cacheback( -[a-z])?' | tr '\n' ,)
[ "$opts" = "  cacheback,  cacheback -m,  cacheback -n,  cacheback -p,  cacheback -q," ] || { echo "FAIL: -h options not in letter order: $opts"; fail=1; }
printf '%s\n' "$help" | grep -qF "https://github.com/oooooooo/cacheback" || { echo "FAIL: -h lacks the project URL"; fail=1; }
printf '%s\n' "$help" | grep -Eq -- 'Installed tool versions|Works with|CB_OS|Find deletable caches' && { echo "FAIL: -h repeats the README"; fail=1; }
# The prompt and the checklist explain themselves on screen (its key line): not repeated in -h.
printf '%s\n' "$help" | grep -Eq -- 'Checklist keys|Delete some of these now|preselected' && { echo "FAIL: -h repeats what the screen shows"; fail=1; }
printf '%s\n' "$all" | awk -F'\t' -v t="$T/.cache/unknownapp" '$2=="review" && $3=="delete" && $4==t' | grep -q . ||
  { echo "FAIL: -t lacks the Other items delete record"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
