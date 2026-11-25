#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2034  # "~/..." is literal cacheback output; $out is read inside eval checks.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# After the report, a terminal run asks before deleting; only selected items inside $HOME go,
# after a second confirmation. Pipes, -n and -t never prompt. CB_ASSUME_TTY=1 stands in for a
# terminal so keystrokes can be piped in.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME CB_ASSUME_TTY
fail=0
setup() {
  T=$(mktemp -d); O=$(mktemp -d)
  mk() { mkdir -p "$1"; head -c "$2" /dev/zero > "$1/a"; }
  mk "$T/.npm/_npx" 5000000        # run: npm cache npx rm --force (biggest, first in the list)
  mk "$T/.npm/_logs" 4000000       # delete
  mk "$T/.cache/unknownapp" 3000000  # Other items: delete
  mk "$T/src/app/node_modules" 2000000  # project, inside $HOME
  mk "$O/proj/node_modules" 1000000     # project, outside $HOME: never offered
  echo "{}" > "$T/src/app/package.json"; echo "{}" > "$O/proj/package.json"
  mkdir -p "$T/bin"
  printf '#!/bin/sh\necho "$@" > "$HOME/npm-called"\n' > "$T/bin/npm"; chmod +x "$T/bin/npm"
}
cleanup() { rm -rf "$T" "$O"; }
run() { # keys args...
  local keys=$1; shift
  printf '%b' "$keys" | (cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 "$@" 2>&1)
}
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
gone() { [ ! -e "$1" ]; }
here() { [ -e "$1" ]; }

CASE="piped run"; setup
out=$(run 'y\n' -p "$T/src")
check eval '! printf "%s" "$out" | grep -q "Delete some"'
check here "$T/.npm/_logs"; cleanup

CASE="answer n"; setup
out=$(CB_ASSUME_TTY=1 run 'n\n' -p "$T/src")
check eval 'printf "%s" "$out" | grep -q "Delete some of these now"'
check here "$T/.npm/_logs"; check here "$T/.cache/unknownapp"; check here "$T/.npm/_npx"
check eval '[ "$(printf "%s" "$out" | grep -c "Nothing was deleted")" -eq 1 ]'; cleanup

CASE="select second item"; setup
# y to the prompt, j (down) to _logs, space selects it, y opens the confirmation, y confirms.
out=$(printf 'y\nj yy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1))
check gone "$T/.npm/_logs"; check here "$T/.npm/_npx"; check here "$T/.cache/unknownapp"
check here "$T/src/app/node_modules"; check eval '[ ! -e "$T/npm-called" ]'; cleanup

CASE="run record runs, and the confirmation and progress line show its command"; setup
out=$(printf 'y\n yy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
check eval '[ "$(cat "$T/npm-called" 2>/dev/null)" = "cache npx rm --force" ]'
check eval 'printf "%s\n" "$out" | grep -qxF "==> npm cache npx rm --force"'
check eval 'printf "%s\n" "$out" | sed -n "/About to run/,/^Delete /p" | grep -qE "^  +[0-9.]+[KMG]  npm cache npx rm --force$"'; cleanup

CASE="select all, outside HOME untouched"; setup
out=$(printf 'y\nayy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" -p "$O" 2>&1))
check gone "$T/.npm/_logs"; check gone "$T/.cache/unknownapp"; check gone "$T/src/app/node_modules"
check here "$O/proj/node_modules"
cleanup

CASE="final confirmation n"; setup
out=$(printf 'y\nayn\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
check here "$T/.npm/_logs"; check here "$T/.cache/unknownapp"; cleanup

CASE="EOF at the prompt"; setup
out=$(printf '' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
check eval 'printf "%s\n" "$out" | grep -q "^Nothing was deleted\.$"'; check here "$T/.npm/_logs"; cleanup

CASE="nothing deletable"; E=$(mktemp -d)
out=$(printf 'y\n' | (cd "$E" && CB_ASSUME_TTY=1 HOME=$E CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$ND:/usr/bin:/bin "$CB" -q 2>&1))
check eval 'printf "%s\n" "$out" | grep -q "^Note: nothing was deleted\."'; rm -rf "$E"

CASE="-n"; setup
out=$(CB_ASSUME_TTY=1 run 'y\nayy\n' -n)
check eval '! printf "%s" "$out" | grep -q "Delete some"'; check here "$T/.npm/_logs"; cleanup

CASE="TERM=dumb"; setup
out=$(printf 'y\nayy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux TERM=dumb PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
check eval '! printf "%s" "$out" | grep -q "Delete some"'; check here "$T/.npm/_logs"; cleanup

[ $fail -eq 0 ] && echo PASS
exit $fail
