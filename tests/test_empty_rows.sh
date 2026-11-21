#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016,SC2034,SC2329  # "~/..." is literal output; checks are eval strings.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH XDG_CACHE_HOME \
  CB_ASSUME_TTY BASH_ENV
# A row that empties a dir (Trash, Logs, the Terraform plugin cache) is measured with its hidden
# entries and deletes them too. What the report, -t and the confirmation show must say the same:
# a command that, pasted, empties the dir including hidden entries and keeps the dir. "rm -rf
# <dir>/*" does not: the shell's * skips names that start with a dot.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
E=$'\033'   # sed's \x1b is GNU only
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; return 1; }; }
f() { mkdir -p "${1%/*}"; head -c "$2" /dev/urandom > "$1"; }
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
H=$T/home; O=$T/outside; mkdir -p "$H" "$O/keep"; f "$O/keep/a" 1000
fill() { # dir: visible, hidden, ".."-prefixed, option-like, spaced names, and a link to outside
  f "$1/visible" 1500000; f "$1/.hidden" 1200000; f "$1/.hdir/x" 1100000; f "$1/sub/.y" 1000000
  f "$1/..x" 10000; f "$1/-rf" 10000; f "$1/a b/.c" 10000; [ -L "$1/link" ] || ln -s "$O/keep" "$1/link"
}
empty() { [ -d "$1" ] && [ -z "$(command ls -A "$1")" ] && [ -s "$O/keep/a" ]; }
run() { (cd "$H" && HOME=$H CB_OS=$1 NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" "${@:2}" 2>&1); }
hs() { awk -v k="$1" 'BEGIN{ if (k>=1048576) printf "%.1fG", k/1048576; else if (k>=1024) printf "%.0fM", k/1024; else printf "%dK", k }'; }
reset() { rm -rf "${H:?}"/.local "${H:?}"/.terraform.d "${H:?}"/Library; }
TR=$H/.local/share/Trash; TF=$H/.terraform.d/plugin-cache; LG=$H/Library/Logs
# Only these rows: the Linux report also lists the host's /var/crash/*.crash.
ours() { grep -E '~/(\.local/share/Trash|\.terraform\.d/plugin-cache|Library/Logs)'; }

# Ubuntu has no zsh by default: the paste is then checked in bash only.
SHS=("bash --norc -c"); if command -v zsh >/dev/null; then SHS+=("zsh -f -c"); else echo "zsh not found: pasting into zsh not checked"; fi
for os in linux mac; do
  # Trash is a Linux entry, Logs a macOS one.
  reset; fill "$TF"
  if [ $os = mac ]; then fill "$LG"; dirs="~/.terraform.d/plugin-cache ~/Library/Logs"
  else fill "$TR"; dirs="~/.local/share/Trash ~/.terraform.d/plugin-cache"; fi
  out=$(run $os -n -q -m 1)
  for d in $dirs; do
    CASE="$os report: $d prints a command that empties it, hidden entries too, and keeps it"
    line=$(printf '%s\n' "$out" | grep -F -- "$d " | grep -F -- '->' | head -1)
    c=${line#*-> }
    check eval '[ -n "$line" ]'
    check eval '[ "$c" = "find $d -mindepth 1 -delete" ]' || continue
    # Pasted into bash and into zsh, as a user would; again on the emptied dir.
    for sh in "${SHS[@]}"; do
      p=$H/${d#\~/}; fill "$p"
      (cd "$H" && HOME=$H $sh "$c") >/dev/null 2>&1; rc=$?
      check eval '[ $rc -eq 0 ] && empty "$p"'
      (cd "$H" && HOME=$H $sh "$c") >/dev/null 2>&1; rc=$?
      check eval '[ $rc -eq 0 ] && empty "$p"'
    done
  done
  CASE="$os report: no rm -rf <dir>/* is printed for these dirs"
  check eval '! printf "%s\n" "$out" | ours | grep -qF "/*"'

  reset; fill "$TF"; if [ $os = mac ]; then fill "$LG"; else fill "$TR"; fi
  CASE="$os -t: empty records label the dir's contents, not <dir>/*, and size the whole dir"
  tsv=$(run $os -t -m 1)
  recs=$(printf '%s\n' "$tsv" | awk -F'\t' '$3 == "empty"')
  check eval '[ "$(printf "%s\n" "$recs" | grep -c .)" -eq 2 ]'
  check eval '! printf "%s\n" "$recs" | cut -f5 | grep -qF "/*"'
  check eval 'printf "%s\n" "$recs" | cut -f4,5 | grep -qxF "$TF	~/.terraform.d/plugin-cache (contents) - Terraform plugin cache"'
  if [ $os = mac ]; then
    check eval 'printf "%s\n" "$recs" | cut -f4,5 | grep -qxF "$LG	~/Library/Logs (contents) - User logs"'
  else
    check eval 'printf "%s\n" "$recs" | cut -f4,5 | grep -qxF "$TR	~/.local/share/Trash (contents) - Trash"'
  fi
  # The size is the whole dir, hidden entries included: what deleting the contents frees.
  while IFS=$'\t' read -r kb _ _ tg _; do
    check [ -n "$tg" ]
    check eval '[ "$kb" = "$(command du -sk "$tg" | cut -f1)" ]'
  done <<< "$recs"
done

for os in linux mac; do
  CASE="$os checklist: the row, the confirmation and the progress line name what is deleted"
  reset
  if [ $os = mac ]; then P=$LG; d="~/Library/Logs"; lb="~/Library/Logs (contents) - User logs"
  else P=$TR; d="~/.local/share/Trash"; lb="~/.local/share/Trash (contents) - Trash"; fi
  fill "$P"; f "$P/files/big" 3000000        # the largest: the first row
  kb=$(command du -sk "$P" | cut -f1)
  out=$(printf 'y\n yy\n' | CB_ASSUME_TTY=1 TERM=xterm run $os -q -m 1 | sed "s/$E\[[0-9;?]*[A-Za-z]//g")
  check eval 'printf "%s\n" "$out" | grep -qF "[cache]   $lb"'
  conf=$(printf '%s\n' "$out" | sed -n '/^About to run/,/^Delete /p')
  check eval 'printf "%s\n" "$conf" | grep -qxF "  $(printf "%7s" "$(hs "$kb")")  find $d -mindepth 1 -delete"'
  check eval 'printf "%s\n" "$out" | grep -qxF "==> find $d -mindepth 1 -delete"'
  check eval '! printf "%s\n" "$out" | ours | grep -qF "/*"'
  check eval 'printf "%s\n" "$out" | grep -qF "Done: 1 succeeded, 0 failed or skipped."'
  # Looked at again: the dir is there and holds nothing, hidden or not; the link's target stays.
  check eval 'empty "$P"'
done

CASE="a parent that resolves outside the home dir: the report prints no command for it"
reset; mkdir -p "$O/tf"; fill "$O/tf/plugin-cache"; ln -s "$O/tf" "$H/.terraform.d"
out=$(run linux -n -q -m 1 | grep -F "~/.terraform.d/plugin-cache")
check eval 'printf "%s\n" "$out" | grep -q "resolves outside your home directory"'
check eval '! printf "%s\n" "$out" | grep -qE "find |rm "'
check eval '[ -s "$O/tf/plugin-cache/visible" ] && [ -s "$O/tf/plugin-cache/.hidden" ]'
rm -rf "${O:?}/tf"

CASE="the dir itself is a link to outside: pasting its command deletes nothing there"
reset; fill "$O/pc"; mkdir -p "$H/.terraform.d"; ln -s "$O/pc" "$TF"
c=$(run linux -n -q -m 0 | grep -F "~/.terraform.d/plugin-cache " | sed -n 's/.*-> //p' | head -1)
check eval '[ -n "$c" ]' && (cd "$H" && HOME=$H bash --norc -c "$c") >/dev/null 2>&1
check eval '[ -s "$O/pc/visible" ] && [ -s "$O/pc/.hidden" ]'
rm -rf "${O:?}/pc"

[ $fail -eq 0 ] && echo PASS
exit $fail
