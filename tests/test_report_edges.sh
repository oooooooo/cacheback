#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2088,SC2034  # checks are eval strings; "~/..." is literal output.
. "$(dirname "$0")/lib/env.sh" || exit 1
# What the user is told when something is off:
# - XDG_CACHE_HOME=~/Library/Caches on macOS lists each cache once, not as ~/.cache and again;
# - with -t, a -p root that is missing, a file or a tool dir is named on stderr (the report,
#   where these notes go otherwise, is not printed), and records of the other roots still come;
# - when the temp file for the checklist cannot be made, the report says why no prompt follows;
# - a delete that fails says what failed: the dir it could not enter (with the raw error), files
#   rm could not delete, a command's exit status.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
CASE=""
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
T=$(mktemp -d) || exit 1; trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT
mk() { mkdir -p "$1"; head -c "${2:-2000000}" /dev/zero > "$1/a"; }

CASE="mac: XDG_CACHE_HOME=~/Library/Caches lists each cache once"
H=$T/m; mk "$H/Library/Caches/pip"; mk "$H/Library/Caches/someapp"
out=$(cd "$H" && HOME=$H XDG_CACHE_HOME=$H/Library/Caches CB_OS=mac NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 2>&1)
check eval '[ "$(printf "%s\n" "$out" | grep -c "^ *[0-9.]*[KMG]  ~/Library/Caches  ")" -eq 1 ]'
check eval '[ "$(printf "%s\n" "$out" | grep -c "^ *[0-9.]*[KMG]  ~/Library/Caches/pip  ")" -eq 1 ]'
check eval '[ "$(printf "%s\n" "$out" | grep -c "=== Other items in ~/Library/Caches")" -eq 1 ]'
check eval 'printf "%s\n" "$out" | grep -q "^ *[0-9.]*[KMG]  ~/Library/Caches/someapp  "'
check eval 'printf "%s\n" "$out" | grep -q "Total of these rows (approx.): 4M"'
rec=$(cd "$H" && HOME=$H XDG_CACHE_HOME=$H/Library/Caches CB_OS=mac PATH=$ND:/usr/bin:/bin "$CB" -t -m 1 2>/dev/null)
check eval '[ "$(printf "%s\n" "$rec" | cut -f4 | sort | uniq -d)" = "" ]'

CASE="-t: bad -p roots are named on stderr, the good one still gives records"
H=$T/p; mk "$H/src/app/node_modules"; echo '{}' > "$H/src/app/package.json"; : > "$H/afile"
mk "$H/.nvm/versions/node/v20/lib/node_modules/x"
(cd "$H" && HOME=$H CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -m 1 -p "$H/nope" -p "$H/afile" -p "$H/.nvm" -p "$H/src" \
  >"$T/out" 2>"$T/err"); rc=$?
check [ "$rc" -eq 0 ]
check eval 'grep -qx "cacheback: -p $H/nope: not found" "$T/err"'
check eval 'grep -qx "cacheback: -p $H/afile: not a directory" "$T/err"'
check eval 'grep -qx "cacheback: -p ~/.nvm: skipped: a tool dir (installed tools are not offered)" "$T/err"'
check eval '[ "$(grep -c "" "$T/err")" -eq 3 ]'
check eval 'awk -F"\t" "\$2==\"project\"{print \$4}" "$T/out" | grep -qx "$H/src/app/node_modules"'
CASE="the report: the same notes, in the report"
out=$(cd "$H" && HOME=$H CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$H/nope" -p "$H/afile" -p "$H/src" 2>&1)
check eval 'printf "%s\n" "$out" | grep -qx "  (not found: $H/nope)"'
check eval 'printf "%s\n" "$out" | grep -qx "  (not a directory: $H/afile)"'

CASE="no temp file for the checklist: the report says why there is no prompt"
H=$T/k; mk "$H/.npm/_logs"
out=$(printf 'y\nayy\n' | (cd "$H" && CB_ASSUME_TTY=1 TERM=xterm TMPDIR=$T/notadir HOME=$H CB_OS=linux NO_COLOR=1 \
  PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1)); rc=$?
check [ "$rc" -eq 0 ]
check eval 'printf "%s\n" "$out" | grep -q "^Note: nothing was deleted, and the delete prompt is not shown: mktemp failed: .*$T/notadir"'
check eval '! printf "%s\n" "$out" | grep -q "Delete some of these now"'
check [ -e "$H/.npm/_logs/a" ]

# Deleting, with keys through a fifo so a dir can be changed after the scan, before the delete.
del() { # home keys hook -> output; hook runs after the prompt shows
  local h=$1 keys=$2 hook=$3; rm -f "$T/keys"; mkfifo "$T/keys"
  ( cd "$h" && CB_ASSUME_TTY=1 TERM=xterm HOME=$h CB_OS=linux NO_COLOR=1 PATH=$h/bin:$ND:/usr/bin:/bin \
    "$CB" -q -m 1 < "$T/keys" > "$T/del.out" 2>&1 ) &
  exec 5>"$T/keys"
  for _ in $(seq 1 100); do grep -q "Delete some of these now" "$T/del.out" 2>/dev/null && break; sleep 0.1; done
  eval "$hook"; printf '%b' "$keys" >&5; exec 5>&-; wait
  cat "$T/del.out"
}
# These two need permissions to be enforced: root (CAP_DAC_OVERRIDE) enters a 000 dir anyway.
mkdir "$T/perm"; chmod 000 "$T/perm"; perm=1; (cd "$T/perm" 2>/dev/null) && perm=0; chmod 755 "$T/perm"
if [ $perm -eq 1 ]; then
  CASE="a dir that cannot be entered: named with the raw error, not \"already gone\""
  H=$T/d1; mk "$H/.cache/locked/inner"; printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$H/.cache/locked/CACHEDIR.TAG"
  out=$(LC_ALL=C del "$H" 'y\n yy\n' 'chmod 000 "$H/.cache"')
  chmod 755 "$H/.cache"
  check eval 'printf "%s\n" "$out" | grep -q "^    failed: cannot enter ~/.cache: Permission denied$"'
  check eval 'printf "%s\n" "$out" | grep -q "^Done: 0 succeeded, 1 failed or skipped."'
  CASE="files rm could not delete"
  H=$T/d2; mk "$H/.cache/stuck/ro"; printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$H/.cache/stuck/CACHEDIR.TAG"; chmod 555 "$H/.cache/stuck/ro"
  out=$(del "$H" 'y\n yy\n' ':')
  chmod 755 "$H/.cache/stuck/ro"
  check eval 'printf "%s\n" "$out" | grep -q "^    failed: some files in ~/.cache/stuck could not be deleted (rm said why, above)$"'
  check [ -e "$H/.cache/stuck/ro/a" ]
else
  echo "note: permissions are not enforced here (root?): the cannot-enter and rm cases are skipped"
fi
CASE="a command that fails: its exit status"
H=$T/d3; mk "$H/.npm/_cacache"
# Without the stub, a real npm on PATH would run.
{ mkdir -p "$H/bin" && printf '#!/bin/sh\nexit 3\n' > "$H/bin/npm" && chmod +x "$H/bin/npm"; } || { echo "FAIL: the npm stub was not made"; exit 1; }
out=$(del "$H" 'y\n yy\n' ':')
check eval 'printf "%s\n" "$out" | grep -q "^    failed: the command exited with 3$"'

[ $fail -eq 0 ] && echo PASS
exit $fail
