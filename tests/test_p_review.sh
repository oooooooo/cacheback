#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2015,SC2329  # checks are eval strings that read the variables.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
# tests/p_review.sh, run on someone's project trees, says what -p offers that it should not and
# what changed since the version before the last change to cacheback: a row whose dir git
# tracks fails (exit 1); rows that version did not offer, or offered and this one does not, are
# listed, a dropped row with the project files next to it (names only), so a wrong drop shows;
# a row only pushed past the top 30 is not called dropped or new. When it cannot compare (no
# git, no base commit) or a cacheback run fails, it says so instead of passing.
R=$(cd "$(dirname "$0")/.." && pwd); PR=$R/tests/p_review.sh
fail=0
CASE=""
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
command -v git >/dev/null || { echo "git not found: skipped"; echo PASS; exit 0; }
# c3f97cc offered by name only; the cases below need that difference.
git -C "$R" cat-file -e c3f97cc:cacheback 2>/dev/null || { echo "no c3f97cc in this clone: skipped"; echo PASS; exit 0; }
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
mk() { mkdir -p "$1"; head -c "${2:-300000}" /dev/urandom > "$1/a"; }
H=$T/home; S=$H/src
mk "$S/app/node_modules"; echo '{}' > "$S/app/package.json"                # offered by both
mk "$S/my docs/target"; : > "$S/my docs/notes.md"                         # dropped: nothing next to it
mk "$S/mono/packages/x/node_modules"; echo '{}' > "$S/mono/package.json"  # dropped: package.json is 2 up
mk "$S/vend/node_modules"; echo '{}' > "$S/vend/package.json"             # offered, but tracked by git
# The developer's git config (signing, hooks, templates) stays out of the fixture.
g() { HOME=$H GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -c commit.gpgsign=false -c user.name=t \
  -c user.email=t@example.invalid "$@"; }
g -C "$S/vend" init -q && g -C "$S/vend" add -f node_modules package.json && g -C "$S/vend" commit -qm vendored ||
  { echo "git commit failed"; exit 1; }
mkdir -p "$S/py/.venv"; head -c 300000 /dev/urandom > "$S/py/.venv/a"; : > "$S/py/.venv/pyvenv.cfg"
run() { (cd "$H" && HOME=${RH:-$H} CB_OS=linux NO_COLOR=1 PATH=${RP:-$ND:/usr/bin:/bin} bash "$PR" "$@" 2>&1); echo "rc=$?"; }
rc() { printf '%s\n' "$out" | tail -1 | grep -qx "rc=$1"; }

CASE="against c3f97cc"
out=$(run -b c3f97cc "$S")
check eval 'printf "%s\n" "$out" | grep -qx "FAIL  -p offers a dir that git tracks: ~/src/vend/node_modules"'
check eval 'printf "%s\n" "$out" | grep -qx "INFO  no longer offered: ~/src/my docs/target (next to it: none)"'
check eval 'printf "%s\n" "$out" | grep -qx "INFO  no longer offered: ~/src/mono/packages/x/node_modules (next to it: none)"'
check eval '! printf "%s\n" "$out" | grep -q "src/app/node_modules"'   # unchanged rows are not listed
check eval '! printf "%s\n" "$out" | grep -q "newly offered"'
check eval 'printf "%s\n" "$out" | grep -q "^compared with c3f97cc"'   # the reader knows what was compared
check rc 1

CASE="a dir dropped with a project file of another kind next to it names that file"
mk "$S/jst/target"; echo '{}' > "$S/jst/package.json"
out=$(run -b c3f97cc "$S")
check eval 'printf "%s\n" "$out" | grep -qx "INFO  no longer offered: ~/src/jst/target (next to it: package.json)"'
rm -rf "$S/jst"

CASE="no base commit in this clone (shallow): not compared, the git check still runs"
out=$(run -b 0000000 "$S")
check eval 'printf "%s\n" "$out" | grep -qx "SKIP  not compared: no commit 0000000 in this clone"'
check eval '! printf "%s\n" "$out" | grep -q "^INFO"'
check eval 'printf "%s\n" "$out" | grep -qx "FAIL  -p offers a dir that git tracks: ~/src/vend/node_modules"'
check rc 1

CASE="compared with an old cacheback file that is the same: no rows, exit 0"
rm -rf "$S/vend"
out=$(run -o "$R/cacheback" "$S")
check eval '! printf "%s\n" "$out" | grep -qE "^(FAIL|INFO|SKIP|ERROR)  "'
check rc 0

CASE="the default base is the version before the last change to cacheback"
base=$(git -C "$R" log -n 2 --format=%h -- cacheback | sed -n 2p)
out=$(run "$S")
check eval 'printf "%s\n" "$out" | grep -q "^compared with $base"'

CASE="cacheback -t fails (HOME=/): an error, exit 2, not a pass"
out=$(RH=/ run -o "$R/cacheback" "$S")
check eval 'printf "%s\n" "$out" | grep -q "^ERROR  cacheback -t exit 1"'
check eval 'printf "%s\n" "$out" | grep -q "HOME"'   # its message is shown
check rc 2

CASE="no git: nothing compared or checked, exit 3"
NG=$T/nogit; mkdir -p "$NG"
for f in /usr/bin/* /bin/*; do n=${f##*/}; [ "$n" = git ] || [ -e "$NG/$n" ] || ln -s "$f" "$NG/$n"; done
out=$(RP=$ND:$NG run "$S")
check eval 'printf "%s\n" "$out" | grep -qx "SKIP  not compared and not checked for dirs git tracks: git not found"'
check rc 3

# A row pushed past the top 30 by bigger new rows is neither dropped nor new. The old version
# here is this one without .venv: the new one adds 3 large .venv rows to 30 node_modules rows.
CASE="the top 30"
rm -rf "$S"; mkdir -p "$S"
for i in $(seq 1 30); do mk "$S/p$i/node_modules" $((100000 + i * 1000)); echo '{}' > "$S/p$i/package.json"; done
for i in 1 2 3; do mk "$S/v$i/.venv" 3000000; : > "$S/v$i/.venv/pyvenv.cfg"; done
sed 's/^    \.venv) \[ -f "\$1\/pyvenv.cfg" \] ;;$/    .venv) return 1 ;;/' "$R/cacheback" > "$T/old"
grep -q '^    .venv) return 1 ;;$' "$T/old" || { echo "FAIL: the old version for the top-30 case was not made"; fail=1; }
out=$(run -o "$T/old" "$S")
for i in 1 2 3; do check eval 'printf "%s\n" "$out" | grep -qx "INFO  newly offered: ~/src/v$i/.venv"'; done
check eval '! printf "%s\n" "$out" | grep -q "no longer offered"'
check eval '[ "$(printf "%s\n" "$out" | grep -c "now below the top 30")" -eq 3 ]'

CASE="a missing root"
out=$(run -o "$R/cacheback" "$T/nope")
check eval 'printf "%s\n" "$out" | grep -q "not found: $T/nope"'

[ $fail -eq 0 ] && echo PASS
exit $fail
