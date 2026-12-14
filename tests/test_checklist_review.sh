#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # checks are eval strings that read the variables and call pos.
. "$(dirname "$0")/lib/env.sh" || exit 1
# The checklist keeps caches (and -p build outputs) apart from review rows: review rows come
# after, under a heading that says what each kind risks; a (select all) never selects them; the
# confirmation lists them apart. A control character in a path is shown as ?, not sent to the
# terminal.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
mk() { mkdir -p "$1"; head -c "$2" /dev/zero > "$1/a"; }
tag() { printf 'Signature: 8a477f597d28d172789f06886806bc55\n' > "$1/CACHEDIR.TAG"; }
setup() {
  T=$(mktemp -d) || exit 1
  mk "$T/.npm/_logs" 1100000                 # cache: delete
  mk "$T/.local/share/Trash/files" 5000000   # review: empty, the largest row
  mk "$T/.cache/tagged" 2000000; tag "$T/.cache/tagged"   # review: delete
}
run() { printf '%b' "$1" | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1); }
pos() { printf '%s\n' "${out#*Delete some of these now?}" | grep -n -F -- "$1" | head -1 | cut -d: -f1; }   # in the checklist

CASE="a selects the caches only"; setup
out=$(run 'y\nayy\n')
check eval '[ ! -e "$T/.npm/_logs" ]'
check eval '[ -e "$T/.local/share/Trash/files/a" ]'
check eval '[ -e "$T/.cache/tagged/a" ]'
rm -rf "$T"

CASE="review rows come after the caches, under a heading with each risk"; setup
out=$(run 'y\nq')
check eval '[ -n "$(pos "~/.npm/_logs")" ] && [ -n "$(pos "~/.local/share/Trash")" ]'
check eval '[ "$(pos "~/.npm/_logs")" -lt "$(pos "~/.local/share/Trash")" ]'
check eval '[ "$(pos "review: not caches")" -lt "$(pos "~/.local/share/Trash")" ]'
check eval '[ "$(pos "review: not caches")" -gt "$(pos "~/.npm/_logs")" ]'
check eval 'printf "%s\n" "$out" | grep -q "Trash: files you deleted"'
check eval 'printf "%s\n" "$out" | grep -q "CACHEDIR.TAG: the app that wrote it"'
check eval '! printf "%s\n" "$out" | grep -q "Docker"'   # only the kinds listed
# The sections say which rows are review: no [cache] or [review] tag on each row.
check eval '! printf "%s\n" "${out#*Delete some of these now?}" | grep -Eq "\[(cache|review|project)\]"'
rm -rf "$T"

CASE="a review row is selected by hand, and the confirmation lists it apart"; setup
out=$(run 'y\n  yy\n')   # select _logs (the cursor moves to Trash), select Trash
check eval '[ ! -e "$T/.npm/_logs" ]'
check eval '[ ! -e "$T/.local/share/Trash/files" ]'
check eval '[ -e "$T/.cache/tagged/a" ]'
conf=$(printf '%s\n' "$out" | sed -n '/About to run/,/^Delete /p')
check eval '[ "$(printf "%s\n" "$conf" | grep -n "rm -rf ~/.npm/_logs" | cut -d: -f1)" -lt "$(printf "%s\n" "$conf" | grep -n "Review items" | cut -d: -f1)" ]'
check eval '[ "$(printf "%s\n" "$conf" | grep -n "Review items" | cut -d: -f1)" -lt "$(printf "%s\n" "$conf" | grep -n "Trash" | cut -d: -f1)" ]'
rm -rf "$T"

CASE="a carriage return in a name is shown as ?"; T=$(mktemp -d) || exit 1
mk "$T/.cache/a"$'\r'"b" 1100000; tag "$T/.cache/a"$'\r'"b"
out=$(run 'y\n yn\nq')
check eval '! printf "%s" "$out" | grep -q "a"$'"'"'\r'"'"'"b"'
check eval 'printf "%s" "$out" | grep -qF "a?b"'
check eval '[ -e "$T/.cache/a"$'"'"'\r'"'"'"b/a" ]'
rm -rf "$T"

[ $fail -eq 0 ] && echo "PASS: review rows are apart from the caches"
exit $fail
