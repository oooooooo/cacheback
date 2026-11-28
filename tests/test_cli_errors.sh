#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
unset XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
# A mistake on the command line or in the environment stops cacheback before it scans, with one
# line on stderr that says what is wrong and the raw error ("cacheback: what: details"); a
# usage mistake adds "Try 'cacheback -h'." and exits 2, anything else exits 1. Nothing goes to
# stdout, so a script reading -t records gets none. A -m value is a number, never code.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
CASE=""
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
H=$T/home; mkdir -p "$H/.npm/_logs"; head -c 2000000 /dev/zero > "$H/.npm/_logs/a"
run() { # args... -> $T/out, $T/err, $T/rc
  (cd "$H" && LC_ALL=C HOME=${RH-$H} CB_OS=${RO-linux} NO_COLOR=1 PATH=${RP:-$ND:/usr/bin:/bin} "$CB" "$@" \
    >"$T/out" 2>"$T/err" </dev/null); echo $? > "$T/rc"
}
is() { # rc line... : exit status, stderr is exactly these lines, stdout empty
  local rc=$1 want; shift; want=$(printf '%s\n' "$@")
  check eval '[ "$(cat "$T/rc")" -eq "$rc" ]'
  check eval '[ ! -s "$T/out" ]'
  [ "$(cat "$T/err")" = "$want" ] || { echo "FAIL: $CASE: stderr was:"; sed 's/^/    /' "$T/err"; fail=1; }
}
TRY="Try 'cacheback -h'."

CASE="an unknown option"; run -z
is 2 "cacheback: unknown option: -z" "$TRY"
CASE="-m without a value"; run -m
is 2 "cacheback: -m needs a value" "$TRY"
for v in 1G abc '' -5 1.5; do
  CASE="-m '$v'"; run -m "$v" -n -q
  is 2 "cacheback: -m expects a whole number of MB: '$v'" "$TRY"
done
CASE="-m holding code: not run"; run -m 'x[$(touch INJ)]' -n -q
check eval '[ ! -e "$H/INJ" ]'
is 2 "cacheback: -m expects a whole number of MB: 'x[\$(touch INJ)]'" "$TRY"
# 08 is not octal: a leading zero is a decimal number like any other.
CASE="-m 08 is 8 MB"; run -m 08 -n -q
check eval '[ "$(cat "$T/rc")" -eq 0 ] && [ ! -s "$T/err" ] && grep -q "=== Known caches (>= 8 MB) ===" "$T/out"'
CASE="a path without -p"; run "$H/src"
is 2 "cacheback: unexpected argument: '$H/src' (to scan a project tree, use -p)" "$TRY"
CASE="-h still works"; run -h
check eval '[ "$(cat "$T/rc")" -eq 0 ] && grep -q "cacheback -p" "$T/out" && [ ! -s "$T/err" ]'

# The environment: exit 1, the raw error at the end where there is one.
CASE="HOME missing"; RH=$T/nope run -n -q
is 1 "cacheback: HOME is not a directory: '$T/nope': No such file or directory"
CASE="HOME a file"; : > "$T/afile"; RH=$T/afile run -n -q
is 1 "cacheback: HOME is not a directory: '$T/afile': Not a directory"
CASE="HOME relative"; RH=rel/home run -n -q
is 1 "cacheback: HOME is not an absolute path: 'rel/home'"
CASE="HOME the root"; RH=/ run -n -q
is 1 "cacheback: HOME is the root directory: '/'"
CASE="HOME with a newline: one line, the newline shown as ?"; RH="$T/a"$'\n'"b" run -n -q
is 1 "cacheback: HOME contains a control character or |: '$T/a?b'"
CASE="an unsupported OS"; mkdir -p "$T/bin"; printf '#!/bin/sh\necho SunOS\n' > "$T/bin/uname"; chmod +x "$T/bin/uname"
RO="" RP=$T/bin:$ND:/usr/bin:/bin run -n -q
is 1 "cacheback: unsupported OS: SunOS (macOS and Linux only)"

[ $fail -eq 0 ] && echo PASS
exit $fail
