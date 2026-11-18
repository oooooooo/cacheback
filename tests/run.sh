#!/usr/bin/env bash
# Runs every tests/test_*.sh against ../cacheback (or the script given as $1).
cd "$(dirname "$0")" || exit 1
fail=0
for t in ./test_*.sh; do
  if out=$("$t" "$@" 2>&1); then echo "ok   $t"; else echo "FAIL $t"; printf '%s\n' "$out" | sed 's/^/     /'; fail=1; fi
done
exit $fail
