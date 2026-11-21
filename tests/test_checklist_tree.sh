#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016,SC2034,SC2329  # "~/..." is literal output; checks are eval strings.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# In the checklist, l (or the right arrow) shows what the current item holds, like dust: its
# dirs two levels down, largest first, with sizes and bars. Any key goes back to the list;
# nothing is selected or deleted by looking. A row that runs a command has no tree.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
fail=0
E=$'\033'   # sed's \x1b is GNU only
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
f() { mkdir -p "${1%/*}"; head -c "$2" /dev/urandom > "$1"; }
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"; printf '#!/bin/sh\nexit 1\n' > "$T/bin/docker"
printf '#!/bin/sh\necho "$@" > "$HOME/npm-called"\n' > "$T/bin/npm"; chmod +x "$T/bin/"*
N=$T/src/app/node_modules
f "$T/src/app/package.json" 10
f "$N/.pnpm/a/big" 2000000; f "$N/.pnpm/b/small" 300000; f "$N/.pnpm/a/deeper/x" 100000
f "$N/lodash/x" 500000; f "$N/react/index.js" 100000
f "$T/.npm/_npx/a" 1500000                      # a run row: npm cache npx rm --force
keys() { printf 'y\n%bq' "$1" | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm \
  PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1); }
hs() { awk -v k="$1" 'BEGIN{ if (k>=1048576) printf "%.1fG", k/1048576; else if (k>=1024) printf "%.0fM", k/1024; else printf "%dK", k }'; }
kb() { du -sk "$1" | cut -f1; }
# The tree screen: from its header to the next list frame.
tree() { local t=${1#*tree of }; printf '%s\n' "${t%%cacheback  *}"; }
# Rows of the tree: "size name" with the drawing removed.
rows() { tree "$1" | sed -n '2,$p' | sed -E "s/$E\[[0-9;]*[A-Za-z]//g" |
  awk 'NF { s = $1; n = $NF; if (s ~ /^[0-9.]+[KMG]$/) print s, n }'; }
want="$(hs "$(kb "$N")") node_modules
$(hs "$(kb "$N/.pnpm")") .pnpm
$(hs "$(kb "$N/.pnpm/a")") a
$(hs "$(kb "$N/.pnpm/b")") b
$(hs "$(kb "$N/lodash")") lodash
$(hs "$(kb "$N/react")") react"

CASE="l shows the dirs two levels down, largest first"
out=$(keys 'lx')
check eval 'tree "$out" | head -1 | grep -q "^~/src/app/node_modules"'
check eval '[ "$(rows "$out")" = "$want" ]'
check eval '! rows "$out" | grep -q deeper'
# Back in the list, nothing selected, nothing deleted.
check eval 'printf "%s\n" "${out##*cacheback  }" | head -1 | grep -q "^0 selected"'
check eval '[ -e "$N/.pnpm/a/big" ] && [ -e "$T/.npm/_npx/a" ] && [ ! -e "$T/npm-called" ]'

CASE="the right arrow opens it; an arrow key goes back without acting"
out=$(keys '\033[C\033[A')
check eval '[ "$(rows "$out")" = "$want" ]'
check eval 'printf "%s\n" "${out##*cacheback  }" | head -1 | grep -q "^0 selected, 0K   (1/"'

CASE="a row that runs a command has no tree"
out=$(keys 'jlx')
check eval 'tree "$out" | grep -q "runs a command: npm cache npx rm --force"'
check eval '[ ! -e "$T/npm-called" ]'

CASE="the key help names the tree and fits 80 columns"
out=$(keys '')
line=$(printf '%s\n' "${out##*cacheback  }" | sed -n 2p | sed "s/$E\[K//")
check eval 'printf "%s\n" "$line" | grep -q "l tree"'
check eval '[ "${#line}" -le 80 ]'

CASE="Ctrl+arrows in the tree go back without leaving keys behind"
out=$(keys 'l\033[1;5A')
check eval 'printf "%s\n" "${out##*cacheback  }" | head -1 | grep -q "^0 selected"'

CASE="a short terminal: the tree is cut to its height and says so"
for i in $(seq 1 15); do f "$T/src/wide/node_modules/d$i/x" $((i * 40000)); done
f "$T/src/wide/package.json" 10
gs=$(command -v stty)
printf '#!/bin/sh\n[ "$1" = size ] && { echo "12 60"; exit 0; }\nexec %s "$@"\n' "$gs" > "$T/bin/stty"; chmod +x "$T/bin/stty"
# wide holds the most (4.8M): the first row.
out=$(keys 'lx'); scr=$(tree "$out")
check eval '[ "$(printf "%s\n" "$scr" | grep -c "")" -le 12 ]'
check eval 'printf "%s\n" "$scr" | grep -q "more lines"'
rm "$T/bin/stty"; rm -rf "$T/src/wide"

CASE="a path with a backslash; a child name with a newline; a child that cannot be read"
# B holds the most readable bytes (4.9M): the first row.
B="$T/src/a\\b/node_modules"; f "$T/src/a\\b/package.json" 10
f "$B/x
y/a" 1400000; f "$B/locked/a" 300000; f "$B/ok/a" 3500000; chmod 000 "$B/locked"
out=$(keys 'lx'); scr=$(tree "$out")
chmod 755 "$B/locked"
check eval 'printf "%s\n" "$scr" | head -1 | grep -qF "~/src/a\\b/node_modules"'
check eval 'rows "$out" | grep -qx "$(hs "$(kb "$B/ok")") ok"'
# "x<newline>y" splits its du line into "x" and "y": no row may name a dir x that is not there.
check eval '! rows "$out" | grep -q " x$"'
check eval 'printf "%s\n" "$scr" | grep -q "could not be read"'
rm -rf "$T/src/a\\b"

CASE="more than 10 dirs: the last ten-th is not drawn as the last, and the rest are counted"
for i in $(seq 1 13); do f "$T/src/many/node_modules/d$i/x" $((i * 30000 + 400000)); done; f "$T/src/many/package.json" 10
out=$(keys 'lx'); scr=$(tree "$out")
check eval 'printf "%s\n" "$scr" | grep -q "└─ ... 3 more"'
check eval '[ "$(printf "%s\n" "$scr" | grep -c "└─ d")" -eq 0 ]'
rm -rf "$T/src/many"

CASE="the header says hard links are counted in full"
out=$(keys 'lx')
check eval 'tree "$out" | head -1 | grep -q "hard links counted in full"'

CASE="a row that empties a dir (action empty); a target gone since the scan"
f "$T/.local/share/Trash/files/big/x" 6000000      # the largest: the first row; an empty row
out=$(keys 'lx')
check eval 'tree "$out" | head -1 | grep -q "^~/.local/share/Trash "'
check eval 'rows "$out" | grep -q " files$"'
# Removed while the checklist is open (a fifo holds the keys until the dir is gone).
mkfifo "$T/k"; ( cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin \
  "$CB" -q -m 1 -p "$T/src" < "$T/k" > "$T/gone.out" 2>&1 ) &
exec 7> "$T/k"; printf 'y\n' >&7; sleep 3; rm -rf "$T/.local/share/Trash"; printf 'lxq' >&7; exec 7>&-; wait
check eval 'grep -q "It cannot be read now" "$T/gone.out"'
rm -f "$T/k"

[ $fail -eq 0 ] && echo PASS
exit $fail
