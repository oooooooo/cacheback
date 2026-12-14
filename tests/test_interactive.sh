#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2034  # "~/..." is literal cacheback output; $out is read inside eval checks.
. "$(dirname "$0")/lib/env.sh" || exit 1
# After the report, a terminal run asks before deleting; only selected items inside $HOME go,
# after a second confirmation. Pipes, -n and -t never prompt. CB_ASSUME_TTY=1 stands in for a
# terminal so keystrokes can be piped in.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
setup() {
  T=$(mktemp -d); O=$(mktemp -d)
  mk() { mkdir -p "$1"; head -c "$2" /dev/zero > "$1/a"; }
  mk "$T/.npm/_npx" 5000000        # run: npm cache npx rm --force (biggest, first in the list)
  mk "$T/.npm/_logs" 4000000       # delete
  mk "$T/.cache/unknownapp" 3000000  # Other items: delete, review (it marks itself a cache)
  printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$T/.cache/unknownapp/CACHEDIR.TAG"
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

# Started inside a project, a run record must not act on it: Yarn Berry's yarn cache clean there
# removes the project's .yarn/cache (committed with zero-installs), and a project's .npmrc or
# uv.toml can move the cache the command cleans. It runs in / , where no project config is.
CASE="a run record runs in /, not in the dir cacheback was started in"; setup
printf '#!/bin/sh\npwd > "$HOME/npm-pwd"\n' > "$T/bin/npm"
out=$(printf 'y\n yy\n' | (cd "$T/src/app" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
check eval '[ "$(cat "$T/npm-pwd" 2>/dev/null)" = / ]'; cleanup

# Run in /, a relative DOCKER_CONFIG would name another dir (and so another context or daemon
# than the one the scan asked): it is made absolute first.
CASE="a relative DOCKER_CONFIG still names the same dir in /"; setup
printf '#!/bin/sh\necho "$DOCKER_CONFIG" > "$HOME/npm-dc"\n' > "$T/bin/npm"
out=$(printf 'y\n yy\n' | (cd "$T/src" && CB_ASSUME_TTY=1 DOCKER_CONFIG=dc HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
check eval '[ "$(cat "$T/npm-dc" 2>/dev/null)" = "$T/src/dc" ]'; cleanup

CASE="select all, outside HOME untouched"; setup
out=$(printf 'y\nayy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" -p "$O" 2>&1))
check gone "$T/.npm/_logs"; check here "$T/.cache/unknownapp"; check gone "$T/src/app/node_modules"   # a: not review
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
