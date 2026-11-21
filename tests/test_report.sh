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
head -c 10000 /dev/zero > "$T/src/app/node_modules/x"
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
printf '%s\n' "$all" | cut -f2-4 | grep -qx "cache	cmd	npm cache npx rm --force" || { echo "FAIL: -t lacks npm cache npx rm --force"; fail=1; }
for want in "cache	rm" "cache	rmc" "project	rm"; do
  printf '%s\n' "$recs" | grep -qx "$want" || { echo "FAIL: -t lacks record: $want"; fail=1; }
done
[ $fail -eq 0 ] && echo PASS
exit $fail
