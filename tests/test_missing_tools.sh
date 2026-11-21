#!/usr/bin/env bash
# shellcheck disable=SC2016  # checks are eval strings.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
unset XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
# A machine without a command cacheback needs (a minimal container without find or awk): it
# says which ones to install, as an RFC 9457 problem on stderr, and stops before scanning, so no
# half report, no records and no prompt. -h works the same way.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; return 1; }; }
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/.npm/_logs"; head -c 2000000 /dev/zero > "$T/home/.npm/_logs/a"
without() { # names... -> a PATH dir with every command of /usr/bin and /bin but those
  local d=$T/path-$*; d=${d// /-}; mkdir -p "$d"
  for f in /usr/bin/* /bin/*; do
    n=${f##*/}; case " $* " in *" $n "*) continue ;; esac
    [ -e "$d/$n" ] || ln -s "$f" "$d/$n"
  done
  printf '%s' "$d"
}
run() { # path-dir args...
  local p=$1; shift
  (cd "$T/home" && LC_ALL=C HOME=$T/home CB_OS=linux NO_COLOR=1 PATH="$ND:$p" /bin/bash "$CB" "$@" >"$T/out" 2>"$T/err"); echo $? > "$T/rc"
}

for args in "-n -q" "-t" "-h" ""; do
  CASE="find and awk missing, cacheback $args"
  # shellcheck disable=SC2086  # args are words
  run "$(without find awk gawk mawk)" $args </dev/null
  check eval '[ "$(cat "$T/rc")" -eq 2 ]'
  check eval '[ ! -s "$T/out" ]'
  check eval 'grep -qx "{\"type\":\"about:blank\",\"title\":\"Required commands not found\",\"detail\":\"cacheback:[0-9]*: missing: awk find; install them with the package manager\"}" "$T/err"'
  check eval '[ "$(grep -c "" "$T/err")" -eq 1 ]'
done

CASE="only find missing: only find is named"
run "$(without find)" -n -q </dev/null
check eval '[ "$(cat "$T/rc")" -eq 2 ]'
check eval 'grep -q "missing: find;" "$T/err"'

CASE="nothing missing: the report runs"
run "$(without)" -n -q -m 1 </dev/null
check eval '[ "$(cat "$T/rc")" -eq 0 ] && [ ! -s "$T/err" ]'
check eval 'grep -q "~/.npm/_logs" "$T/out"'

CASE="ls and stty missing: neither is needed for -t or -n"
run "$(without ls stty)" -t -m 1 </dev/null
check eval '[ "$(cat "$T/rc")" -eq 0 ] && grep -q "_logs" "$T/out"'
run "$(without ls stty)" -n -q -m 1 </dev/null
check eval '[ "$(cat "$T/rc")" -eq 0 ]'

# Only the checked commands (plus env, for the shebang): every path runs without "not found",
# so a command used but not checked fails here instead of halfway on a minimal machine.
CASE="only the checked commands: report, -p, -t, tree view and deleting all run"
O=$T/only; mkdir -p "$O"
for c in $(sed -n '/^for c in awk/,/; do$/p' "$CB" | sed 's/^for c in //; s/; do$//; s/\\$//') env; do
  f=$(PATH=/usr/bin:/bin command -v "$c") && ln -s "$f" "$O/$c"
done
mkdir -p "$T/home/src/app/node_modules/x" "$T/home/.npm/_npx"; printf '{}' > "$T/home/src/app/package.json"
head -c 1500000 /dev/zero > "$T/home/src/app/node_modules/x/a"; head -c 1200000 /dev/zero > "$T/home/.npm/_npx/a"
printf '#!/bin/sh\necho "$@" > "$HOME/npm-called"\n' > "$O/npm"; chmod +x "$O/npm"
run "$O" -n -m 1 -p "$T/home/src" </dev/null
check eval '[ "$(cat "$T/rc")" -eq 0 ] && grep -q "~/src/app/node_modules" "$T/out"'
check eval '! grep -q "not found" "$T/err"'
run "$O" -t -m 1 -p "$T/home/src" </dev/null
check eval '[ "$(cat "$T/rc")" -eq 0 ] && ! grep -q "not found" "$T/err"'
printf 'y\nlxayy\n' | CB_ASSUME_TTY=1 TERM=xterm run "$O" -q -m 1 -p "$T/home/src"
check eval '! grep -q "not found" "$T/out" "$T/err"'
check eval 'grep -q "tree of" "$T/out"'
check eval '[ ! -e "$T/home/src/app/node_modules" ] && [ ! -e "$T/home/.npm/_logs" ] && [ -e "$T/home/npm-called" ]'

CASE="an unknown option: the usage goes to stderr, exit 1"
run "$(without)" -z </dev/null
check eval '[ "$(cat "$T/rc")" -eq 1 ] && [ ! -s "$T/out" ] && grep -q "cacheback -p" "$T/err"'

[ $fail -eq 0 ] && echo PASS
exit $fail
