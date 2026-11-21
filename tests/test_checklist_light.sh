#!/usr/bin/env bash
# shellcheck disable=SC2016  # stub scripts are written with literal $ variables.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Moving the cursor in the checklist starts no awk (it used to run once per visible row on every
# key), selecting starts at most one, and the screen still shows the same sizes and totals.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
fail=0
for i in $(seq 1 40); do
  mkdir -p "$T/src/p$i/node_modules"; head -c $((i * 30000)) /dev/urandom > "$T/src/p$i/node_modules/a"
done
mkdir -p "$T/bin"
for t in awk stty; do # the real tool's path differs between macOS and Linux
  printf '#!/bin/sh\necho %s >> "$HOME/calls.log"\nexec %s "$@"\n' "$t" "$(command -v $t)" > "$T/bin/$t"
done
printf '#!/bin/sh\nexit 1\n' > "$T/bin/docker"; chmod +x "$T/bin/"*
run() { # keys -> screen output; calls.log lists the awk/stty calls
  : > "$T/calls.log"
  printf 'y\n%bq' "$1" | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm \
    PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1)
}
n() { grep -c "^$1$" "$T/calls.log"; }
# Sizes as du measures them on this filesystem, printed the way cacheback prints them.
hs() { awk -v k="$1" 'BEGIN{ if (k>=1048576) printf "%.1fG", k/1048576; else if (k>=1024) printf "%.0fM", k/1024; else printf "%dK", k }'; }
K=(); ALL=0; for i in $(seq 11 40); do K[i]=$(du -sk "$T/src/p$i/node_modules" | cut -f1); ALL=$((ALL + K[i])); done
H30=$(hs $ALL); H29=$(hs $((ALL - K[38]))); H40=$(hs "${K[40]}")
col() { printf '%7s' "$(hs "$1")"; }   # the size column
run "" > /dev/null; a0=$(n awk); s0=$(n stty)
moves=$(printf 'j%.0s' $(seq 1 28))'\033[B\033[B'$(printf 'k%.0s' $(seq 1 27))'\033[A'
run "$moves" > /dev/null; a1=$(n awk); s1=$(n stty)
[ "$a1" -eq "$a0" ] || { echo "FAIL: awk runs $a0 times with no keys, $a1 times after 58 moves"; fail=1; }
[ "$s1" -eq $((s0 + 58)) ] || { echo "FAIL: stty size is not read once per key ($s0 -> $s1)"; fail=1; }
# A selection key may format the new total once (6 selection keys here).
out=$(run "$(printf 'j%.0s' $(seq 1 30))$(printf ' %.0s' $(seq 1 5))kkka"); a2=$(n awk)
[ "$a2" -le $((a0 + 6)) ] || { echo "FAIL: awk runs $a0 times with no keys, $a2 times after 6 selections"; fail=1; }
# The last frame: the project scan offers the 30 largest (p40..p11); the cursor went to the end
# (j stops there), space toggled the last row 5 times, k moved to p14, a selected everything.
last=${out##*cacheback  }
chk() { printf '%s\n' "$last" | grep -Eq -- "$1" || { echo "FAIL: last frame lacks: $1"; fail=1; }; }
chk "^30 selected, $H30   \\(27/30\\)"
chk "^  \\[x\\] $(col "${K[31]}")  \\[project\\] ~/src/p31/node_modules - then npm/pnpm/yarn install"
chk "^> \\[x\\] $(col "${K[14]}")  \\[project\\] ~/src/p14/node_modules "
# The selected total follows every selection key: on and off, all and none, all but one, and the
# confirmation screen (then n goes back to the list).
out=$(run ' k aaaj y\nn')
hdrs=$(printf '%s\n' "$out" | grep -o 'cacheback  [0-9]* selected, [^ ]*   ([0-9]*/30)' | sed 's/^cacheback  //' | uniq)
want="0 selected, 0K   (1/30)
1 selected, $H40   (2/30)
1 selected, $H40   (1/30)
0 selected, 0K   (2/30)
30 selected, $H30   (2/30)
0 selected, 0K   (2/30)
30 selected, $H30   (2/30)
30 selected, $H30   (3/30)
29 selected, $H29   (4/30)"
[ "$hdrs" = "$want" ] || { echo "FAIL: headers:"; printf '%s\n' "$hdrs"; fail=1; }
conf=${out##*About to run}
printf '%s\n' "$conf" | grep -qF "Delete 29 item(s), about $H29? [y/N] " || { echo "FAIL: confirmation total"; fail=1; }
printf '%s\n' "$conf" | grep -qx "  $(col "${K[40]}")  rm -rf ~/src/p40/node_modules" || { echo "FAIL: confirmation row p40"; fail=1; }
printf '%s\n' "$conf" | grep -qx "  $(col "${K[31]}")  rm -rf ~/src/p31/node_modules" || { echo "FAIL: confirmation row p31"; fail=1; }
printf '%s\n' "${conf%%Delete 29*}" | grep -q 'p38/node_modules' && { echo "FAIL: unselected p38 in the confirmation"; fail=1; }
printf '%s\n' "$conf" | grep -qF "cacheback  29 selected, $H29   (4/30)" || { echo "FAIL: no list after n"; fail=1; }
# Arrow keys with Ctrl/Shift and other escape sequences are ignored as a whole: their last byte
# (A, B, ~, ...) is not read as a key (A selected everything): Ctrl/Shift arrows, Alt+Up as
# ESC ESC [ A (also not read as Up: j first, so a move would show), the Linux console's F1
# (ESC [ [ A), Page Up. Plain arrows still move.
out=$(run 'j\033\033[A\033[[A\033[1;5A\033[1;2B\033[5~\033[1;5D\033[3;2~\033OB\033[Bj')
hdrs=$(printf '%s\n' "$out" | grep -o 'cacheback  [0-9]* selected, [^ ]*   ([0-9]*/30)' | sed 's/^cacheback  //' | uniq)
want='0 selected, 0K   (1/30)
0 selected, 0K   (2/30)
0 selected, 0K   (3/30)
0 selected, 0K   (4/30)
0 selected, 0K   (5/30)'
[ "$hdrs" = "$want" ] || { echo "FAIL: modified arrows changed the list:"; printf '%s\n' "$hdrs"; fail=1; }
# Line wrap is off while the list is shown (a wide label would wrap and scroll the header off)
# and on again whenever the list is left: for the confirmation (y, then n back) and on quit.
E=$'\033'
out=$(run ' y\nn')
on=$(printf '%s' "$out" | grep -o "$E\[?1049h$E\[?25l$E\[?7l" | wc -l)
off=$(printf '%s' "$out" | grep -o "$E\[?7h$E\[?25h$E\[?1049l" | wc -l)
[ "$on" -eq 2 ] && [ "$off" -eq 2 ] || { echo "FAIL: wrap off/on around the list: $on/$off of 2/2"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
