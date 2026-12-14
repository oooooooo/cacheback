#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034  # the child bash expands its own variables; checks read out in eval.
. "$(dirname "$0")/lib/env.sh" || exit 1
# A filesystem mounted inside a selected dir (a bind mount of a project, a share, a disk) holds
# data that lives elsewhere: deleting the dir must not delete through it. The checklist skips a
# dir with a mount at or below it in the mount table (Linux; bind mounts of the same disk too),
# and deleting never crosses to another filesystem (find -xdev), which covers systems without
# that table. Real mounts need a user namespace (unshare -r -m); without one only the
# mount-table cases run.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mk() { mkdir -p "$1"; head -c 1100000 /dev/zero > "$1/a"; }
nd() { mktemp -d "$W/t.XXXXXX"; }
P=$ND:/usr/bin:/bin
all() { printf 'y\nayy\n' | env CB_ASSUME_TTY=1 NO_COLOR=1 TERM=xterm PATH="$P" "$@" 2>&1; }
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }

# The mount table as /proc/self/mountinfo spells it: field 5 is the mount point, with a space,
# tab, newline and backslash written as \040, \011, \012 and \134.
mi() { printf '36 25 0:32 / %s rw,relatime shared:1 - tmpfs tmpfs rw\n' "$@"; }

CASE="a mount point inside a delete target, its name with a space"; T=$(nd)
mk "$T/.npm/_logs"; mk "$T/.npm/_logs/my disk"; mi /proc "$T/.npm/_logs/my\\040disk" > "$W/mi"
out=$(cd "$T" && all HOME="$T" CB_OS=linux CB_MOUNTINFO="$W/mi" "$CB" -q -m 1)
check [ -s "$T/.npm/_logs/my disk/a" ]
check [ -s "$T/.npm/_logs/a" ]
check eval 'printf "%s\n" "$out" | grep -q "skipped: a filesystem is mounted inside it"'

CASE="a mount point inside an empty target"; T=$(nd)
mk "$T/.terraform.d/plugin-cache/p"; mi "$T/.terraform.d/plugin-cache/p" > "$W/mi"
out=$(cd "$T" && all HOME="$T" CB_OS=linux CB_MOUNTINFO="$W/mi" "$CB" -q -m 1)
check [ -s "$T/.terraform.d/plugin-cache/p/a" ]
check eval 'printf "%s\n" "$out" | grep -q "skipped: a filesystem is mounted inside it"'

CASE="a mount next to the target, its name only starting the same"; T=$(nd)
mk "$T/.npm/_logs"; mkdir -p "$T/.npm/_logsX"; mi "$T/.npm/_logsX" "$T/.npm" > "$W/mi"
out=$(cd "$T" && all HOME="$T" CB_OS=linux CB_MOUNTINFO="$W/mi" "$CB" -q -m 1)
check [ ! -e "$T/.npm/_logs" ]
check eval '! printf "%s\n" "$out" | grep -q "mounted inside"'

if ! command -v unshare >/dev/null 2>&1 || ! unshare -r -m true 2>/dev/null; then
  [ "$fail" -eq 0 ] && echo "PASS (mount table only: no user namespaces here for real mounts)"
  exit "$fail"
fi
# Real tmpfs mounts. With CB_MOUNTINFO=/dev/null the table shows none, so only -xdev stops it.
for table in real none; do
  for kind in delete empty; do
    CASE="a real mount inside a $kind target, mount table: $table"; T=$(nd)
    if [ $kind = delete ]; then d=$T/.npm/_logs; else d=$T/.terraform.d/plugin-cache; fi
    mk "$d"; mkdir -p "$d/m"
    mt=""; [ $table = none ] && mt=/dev/null
    out=$(cd "$T" && unshare -r -m bash -c '
      mount -t tmpfs t "$1/m" && echo keep > "$1/m/keep" || exit 9
      printf "y\nayy\n" | env CB_ASSUME_TTY=1 NO_COLOR=1 TERM=xterm PATH="$2" HOME="$3" CB_OS=linux \
        ${4:+CB_MOUNTINFO=$4} "$5" -q -m 1 2>&1
      [ -s "$1/m/keep" ] && echo KEPT' _ "$d" "$P" "$T" "$mt" "$CB")
    check eval 'printf "%s\n" "$out" | grep -qx KEPT'
    if [ $table = real ]; then
      check eval 'printf "%s\n" "$out" | grep -q "skipped: a filesystem is mounted inside it"'
    fi
  done
done
[ "$fail" -eq 0 ] && echo "PASS: nothing is deleted through a mount"
exit "$fail"
