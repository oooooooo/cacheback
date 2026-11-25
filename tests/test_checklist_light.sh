#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015  # stub scripts are written with literal $ variables; A && B || FAIL fails when either is false.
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
  echo "{}" > "$T/src/p$i/package.json"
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
D="[0-9]{4}-[0-9]{2}-[0-9]{2}  "   # the date column: each package.json dates its project
run "" > /dev/null; a0=$(n awk); s0=$(n stty)
moves=$(printf 'j%.0s' $(seq 1 28))'\033[B\033[B'$(printf 'k%.0s' $(seq 1 27))'\033[A'
# 30 moves down from 1/30 wrap back to 1/30, the 28 moves up wrap at the first k: 3/30.
out=$(run "$moves"); a1=$(n awk); s1=$(n stty)
printf '%s\n' "${out##*cacheback  }" | grep -q '^0 selected, 0K   (3/30)' || { echo "FAIL: 58 moves do not end on 3/30"; fail=1; }
[ "$a1" -eq "$a0" ] || { echo "FAIL: awk runs $a0 times with no keys, $a1 times after 58 moves"; fail=1; }
[ "$s1" -eq $((s0 + 58)) ] || { echo "FAIL: stty size is not read once per key ($s0 -> $s1)"; fail=1; }
# A selection key may format the new total once (6 selection keys here).
out=$(run "$(printf 'j%.0s' $(seq 1 29))$(printf ' %.0s' $(seq 1 5))kkka"); a2=$(n awk)
[ "$a2" -le $((a0 + 6)) ] || { echo "FAIL: awk runs $a0 times with no keys, $a2 times after 6 selections"; fail=1; }
# The last frame: the project scan offers the 30 largest (p40..p11); the cursor went to the end,
# space toggled the last row 5 times (space stays there), k moved to p14, a selected everything.
last=${out##*cacheback  }
chk() { printf '%s\n' "$last" | grep -Eq -- "$1" || { echo "FAIL: last frame lacks: $1"; fail=1; }; }
chk "^30 selected, $H30   \\(27/30\\)"
chk "^  \\[x\\] $(col "${K[31]}")  \\[project\\] $D~/src/p31/node_modules - then npm/pnpm/"   # the date column cuts the rest
chk "^> \\[x\\] $(col "${K[14]}")  \\[project\\] $D~/src/p14/node_modules "
# The cursor wraps: up or k on the first row goes to the last one (p11, scrolled into view), down
# or j on the last row goes back to the first (p40).
frames() { printf '%s\n' "$1" | grep -o 'cacheback  [0-9]* selected, [^ ]*   ([0-9]*/30)' | sed 's/.*(//; s/)$//' | uniq | paste -sd' ' -; }
for keys in 'k' '\033[A'; do
  out=$(run "$keys")
  [ "$(frames "$out")" = "1/30 30/30" ] || { echo "FAIL: $keys on the first row: $(frames "$out")"; fail=1; }
  last=${out##*cacheback  }
  printf '%s\n' "$last" | grep -Eq "^> \\[ \\] $(col "${K[11]}")  \\[project\\] $D~/src/p11/node_modules " ||
    { echo "FAIL: $keys on the first row: the last row p11 is not under the cursor"; fail=1; }
  # The window scrolled to the end: the 21 rows p31..p11, no p32.
  printf '%s\n' "$last" | grep -q 'p31/node_modules' && ! printf '%s\n' "$last" | grep -q 'p32/node_modules' ||
    { echo "FAIL: $keys on the first row: the window does not show p31..p11"; fail=1; }
done
for keys in 'j' '\033[B'; do
  out=$(run "k$keys")
  [ "$(frames "$out")" = "1/30 30/30 1/30" ] || { echo "FAIL: $keys on the last row: $(frames "$out")"; fail=1; }
  last=${out##*cacheback  }
  printf '%s\n' "$last" | grep -Eq "^> \\[ \\] $(col "${K[40]}")  \\[project\\] $D~/src/p40/node_modules " ||
    { echo "FAIL: $keys on the last row: the first row p40 is not under the cursor"; fail=1; }
  printf '%s\n' "$last" | grep -q 'p20/node_modules' && ! printf '%s\n' "$last" | grep -q 'p19/node_modules' ||
    { echo "FAIL: $keys on the last row: the window does not show p40..p20"; fail=1; }
done
# The row the cursor wrapped to is the one selected and the one the confirmation lists; space
# there stays on it.
out=$(run 'k y\nn')
printf '%s\n' "${out%%About to run*}" | grep -qF "cacheback  1 selected, $(hs "${K[11]}")   (30/30)" ||
  { echo "FAIL: space after the wrap does not select p11 and stay on 30/30"; fail=1; }
conf=${out##*About to run}; conf=${conf%%Delete 1 item*}
[ "$(printf '%s\n' "$conf" | grep -c 'rm -rf')" -eq 1 ] && printf '%s\n' "$conf" | grep -qx "  $(col "${K[11]}")  rm -rf ~/src/p11/node_modules" ||
  { echo "FAIL: the confirmation does not list p11 alone:"; printf '%s\n' "$conf"; fail=1; }
# One row: every move stays on it, space selects it.
O=$(mktemp -d) || exit 1; mkdir -p "$O/src/p/node_modules"; head -c 300000 /dev/urandom > "$O/src/p/node_modules/a"
echo "{}" > "$O/src/p/package.json"
out=$(printf 'y\nkj\033[A\033[B q' | (cd "$O" && CB_ASSUME_TTY=1 HOME=$O CB_OS=linux NO_COLOR=1 TERM=xterm \
  PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$O/src" 2>&1)); rm -rf "$O"
hdrs=$(printf '%s\n' "$out" | grep -o 'cacheback  [0-9]* selected, [^ ]*   ([0-9]*/1)' | sed 's/ selected.*(/ /; s/)$//' | uniq | paste -sd' ' -)
[ "$hdrs" = "cacheback  0 1/1 cacheback  1 1/1" ] || { echo "FAIL: one row: $hdrs"; fail=1; }
printf '%s\n' "${out##*cacheback  }" | grep -q '^> \[x\] .*~/src/p/node_modules' || { echo "FAIL: one row: not selected under the cursor"; fail=1; }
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
