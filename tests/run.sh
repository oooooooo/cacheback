#!/usr/bin/env bash
# Runs every tests/test_*.sh against ../cacheback (or the script given as $1). A test that exits
# 77 could not run here (a tool it needs is missing) and is shown as skip, not as passed.
cd "$(dirname "$0")" || exit 1
. lib/env.sh || exit 1
fail=0
for t in ./test_*.sh; do
  # Without lib/env.sh a test may reach the real docker (select-all removed real images twice).
  # shellcheck disable=SC2016  # the line is matched as written
  grep -qxF '. "$(dirname "$0")/lib/env.sh" || exit 1' "$t" || { echo "FAIL $t: does not source lib/env.sh"; fail=1; continue; }
  out=$("$t" "$@" 2>&1); rc=$?
  case $rc in
    0) echo "ok   $t" ;;
    77) echo "skip $t: $(printf '%s\n' "$out" | tail -1)" ;;
    *) echo "FAIL $t"; printf '%s\n' "$out" | sed 's/^/     /'; fail=1 ;;
  esac
done
exit $fail
