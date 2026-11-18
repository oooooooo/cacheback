#!/usr/bin/env bash
# shellcheck disable=SC2016  # The tool name is a literal string with shell metacharacters.
# asdf/SDKMAN tool dirs whose names are not plain words are skipped: the name is part of the
# hint template, so it never reaches a printed hint or a -t command that cacheback-clean runs.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
tool='x;touch PWNED $y'
mkdir -p "$T/.asdf/installs/$tool/1.0" "$T/.asdf/installs/$tool/2.0" \
         "$T/.sdkman/candidates/$tool/1.0" "$T/.sdkman/candidates/$tool/2.0" \
         "$T/.asdf/installs/nodejs/1.0" "$T/.asdf/installs/nodejs/2.0"
fail=0
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=/usr/bin:/bin "$CB" -t)
printf '%s\n' "$tsv" | grep -q 'PWNED' && { echo "FAIL: -t lists the odd tool name"; fail=1; }
printf '%s\n' "$tsv" | grep -q 'asdf uninstall nodejs 1.0' || { echo "FAIL: plain tool name not listed"; fail=1; }
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=/usr/bin:/bin "$CB" -q 2>&1)
printf '%s\n' "$out" | grep -q 'PWNED' && { echo "FAIL: report lists the odd tool name"; fail=1; }
[ -e "$T/PWNED" ] && { echo "FAIL: a tool name ran a command"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
