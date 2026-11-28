#!/usr/bin/env bash
# shellcheck disable=SC2016  # the samples are literal bash source.
. "$(dirname "$0")/lib/env.sh" || exit 1
# macOS runs cacheback with /bin/bash 3.2, which finds the end of a $( ) by counting parentheses
# and quotes: a case pattern's ")" inside it, or an apostrophe in a here-document inside it,
# ends it in the wrong place, and the whole script fails to parse ("syntax error near
# unexpected token"). bash 4+ parses the inside, so `bash -n` on Linux misses it.
# With /bin/bash 3.2 (a Mac) the real parser checks the script; elsewhere
# tests/lib/bash32_comsub.py cuts every $( ) as bash 3.2 does and parses each piece.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
LIB=$(cd "$(dirname "$0")" && pwd)/lib/bash32_comsub.py
fail=0
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT

case $(/bin/bash -c 'echo "${BASH_VERSINFO[0]}"' 2>/dev/null) in
  3)
    /bin/bash -n "$CB" || { echo "FAIL: /bin/bash 3.2 cannot parse $CB"; fail=1; } ;;
  *)
    command -v python3 >/dev/null || { echo "python3 not found: bash 3.2 parsing not checked"; exit 77; }
    # The check finds what bash 3.2 fails on (without these it could pass on anything).
    printf 'x=$(printf "%%s\\n" a | while read -r v; do\n  case $v in a|b) echo y ;; esac\ndone)\n' > "$T/case.sh"
    printf "L=\$(cat <<EOF\nCorepack's cache\nEOF\n)\necho \"\$L\"\n" > "$T/heredoc.sh"
    printf 'x=$(printf "%%s\\n" a | while read -r v; do\n  case $v in (a|b) echo y ;; esac\ndone)\nn=$((1 + 2))\n' > "$T/good.sh"
    for s in case heredoc; do
      bash -n "$T/$s.sh" || { echo "FAIL: sample $s.sh does not even parse in bash $BASH_VERSION"; fail=1; }
      python3 -I "$LIB" "$T/$s.sh" >/dev/null && { echo "FAIL: the check misses sample $s.sh"; fail=1; }
    done
    python3 -I "$LIB" "$T/good.sh" || { echo "FAIL: the check flags sample good.sh"; fail=1; }
    python3 -I "$LIB" "$CB" || { echo "FAIL: bash 3.2 would not parse $CB (lines above)"; fail=1; } ;;
esac

[ $fail -eq 0 ] && echo PASS
exit $fail
