#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016,SC2329  # "~/..." is literal output; checks are eval strings.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Project rows (-p) show when the project beside the build output last changed, and the size that
# deleting frees: files hard-linked from outside (pnpm's store) stay and are named in the note.
# The checklist sorts by that date (oldest first) or by size with s, keeping the cursor's item.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
fail=0
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
f() { mkdir -p "${1%/*}"; head -c "$2" /dev/urandom > "$1"; }   # zeros may be compressed to 0K
# Set every entry outside node_modules and .git to the time stamp (touch -t, POSIX).
stamp() { find "$1" \( -name node_modules -o -name .git \) -prune -o -exec touch -t "$2" {} +; }
setup() {
  T=$(mktemp -d) || exit 1
  f "$T/store/v3/big" 4000000                       # pnpm's content-addressed store
  f "$T/src/linked/package.json" 10; f "$T/src/linked/node_modules/own" 1500000
  mkdir -p "$T/src/linked/node_modules/.pnpm"; ln "$T/store/v3/big" "$T/src/linked/node_modules/.pnpm/big"
  stamp "$T/src/linked" 202502030405
  f "$T/src/inner/package.json" 10; f "$T/src/inner/node_modules/a" 2500000
  ln "$T/src/inner/node_modules/a" "$T/src/inner/node_modules/b"   # both links inside: freed
  stamp "$T/src/inner" 202301020304
  f "$T/src/old/package.json" 10; f "$T/src/old/lib/x.js" 10; f "$T/src/old/node_modules/a" 3000000
  f "$T/src/old/.git/FETCH_HEAD" 10                 # a fetch is not a change to the project
  stamp "$T/src/old" 202201010000; touch -t 202403031200 "$T/src/old/lib/x.js"
  # nothing beside it: no date (a .venv shows it is one by itself, a node_modules needs a package.json)
  f "$T/src/bare/.venv/pyvenv.cfg" 10; f "$T/src/bare/.venv/a" 500000
  f "$T/.cache/unknownapp/a" 5000000                # an "Other items" row: no date
}
cleanup() { rm -rf "$T"; }
cb() { (cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" "$@" 2>&1); }
keys() { printf '%b' "$1" | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm \
  PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1); }
n=' +\(then npm/pnpm/yarn install'
# Sizes as du measures them on this filesystem, printed the way cacheback prints them.
kb() { du -sk "$1" | cut -f1; }
hs() { awk -v k="$1" 'BEGIN{ if (k>=1048576) printf "%.1fG", k/1048576; else if (k>=1024) printf "%.0fM", k/1024; else printf "%dK", k }'; }

CASE="report"; setup
out=$(cb -n); sec=${out#*=== Regenerable build outputs in project trees (top 30) ===}; sec=${sec%%===*}
row() { printf '%s\n' "$sec" | grep -Exq -- "$1" || { echo "FAIL: $CASE: no row: $1"; fail=1; }; }
big=$(kb "$T/store/v3/big")
row " +$(hs "$(kb "$T/src/old/node_modules")")  ~/src/old/node_modules, modified 2024-03-03 +-> rm -rf ~/src/old/node_modules$n\)"
row " +$(hs "$(kb "$T/src/inner/node_modules")")  ~/src/inner/node_modules, modified 2023-01-02 +-> rm -rf ~/src/inner/node_modules$n\)"
row " +$(hs $(($(kb "$T/src/linked/node_modules") - big)))  ~/src/linked/node_modules, modified 2025-02-03 +-> rm -rf ~/src/linked/node_modules$n; $(hs "$big") more is hard-linked from elsewhere and stays\)"
row " +$(hs "$(kb "$T/src/bare/.venv")")  ~/src/bare/\.venv +-> rm -rf ~/src/bare/\.venv +\(then uv sync / python -m venv\)"
# Ordered by the size that is freed: linked holds the most, but most of it is the store's.
check eval '[ "$(printf "%s\n" "$sec" | sed -n "s|^ *[^ ]*  ~/src/\([a-z]*\)/.*|\1|p" | tr "\n" " ")" = "old inner linked bare " ]'
cleanup

CASE="-t records"; setup
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -p "$T/src" 2>/dev/null | awk -F'\t' '$2=="project"')
rec() { printf '%s\n' "$tsv" | awk -F'\t' -v t="$T/src/$1/node_modules" '$4==t'; }
check eval '[ "$(rec linked | cut -f1)" -eq $(($(du -sk "$T/src/linked/node_modules" | cut -f1) - $(du -sk "$T/store/v3/big" | cut -f1))) ]'
check eval '[ "$(rec inner | cut -f1)" -eq "$(du -sk "$T/src/inner/node_modules" | cut -f1)" ]'
check eval '[ "$(rec old | cut -f5)" = "~/src/old/node_modules, modified 2024-03-03 - then npm/pnpm/yarn install" ]'
check eval '[ "$(printf "%s\n" "$tsv" | awk -F"\t" -v t="$T/src/bare/.venv" '\''$4==t'\'' | cut -f5)" = "~/src/bare/.venv - then uv sync / python -m venv" ]'
cleanup

# Rows of the last frame, top to bottom: "> " marks the cursor; the date column is skipped.
frame() { local l=${1##*cacheback  }; printf '%s\n' "$l" | sed -n '3,$p' | grep -o '^..\[.\] .*' |
  sed -E 's/^(..)\[(.)\] +[^ ]+  \[[a-z]+\] +([0-9]{4}-[0-9]{2}-[0-9]{2} +)?~\/(src\/)?([.a-z0-9-]+).*/\1\2\5/'; }
CASE="s sorts by date, oldest first, undated last; the cursor stays on its item"; setup
out=$(keys 'y\njsq')
check eval '[ "$(frame "$out" | tr "\n" ,)" = "   inner,>  old,   linked,   .cache,   bare," ]'
check eval 'printf "%s\n" "${out##*cacheback  }" | head -1 | grep -q "(2/5)   sorted by date"'
cleanup

CASE="s again sorts by size"; setup
out=$(keys 'y\njssq')
check eval '[ "$(frame "$out" | tr "\n" ,)" = "   .cache,>  old,   inner,   linked,   bare," ]'
check eval 'printf "%s\n" "${out##*cacheback  }" | head -1 | grep -q "(2/5)   sorted by size"'
cleanup

CASE="select after sorting deletes that item"; setup
# s (date order: inner old linked .cache bare; the cursor stays on .cache), j to bare, space
# selects it, y, y. In size order j would have gone to old.
out=$(keys 'y\nsj yy\n')
check eval '[ ! -e "$T/src/bare/.venv" ]'
check eval '[ -e "$T/src/old/node_modules/a" ] && [ -e "$T/src/inner/node_modules/a" ]'
check eval '[ -e "$T/src/linked/node_modules/own" ] && [ -e "$T/.cache/unknownapp/a" ]'
check eval '[ -e "$T/store/v3/big" ]'
cleanup

CASE="a date in the path is not the row's date"; setup
f "$T/src/2019-12-31-talk/package.json" 10; f "$T/src/2019-12-31-talk/node_modules/a" 100000
stamp "$T/src/2019-12-31-talk" 202506010000
out=$(keys 'y\nsq')
check eval '[ "$(frame "$out" | tr "\n" ,)" = "   inner,   old,   linked,   2019-12-31-talk,>  .cache,   bare," ]'
cleanup

CASE="selected before sorting: the same items are confirmed and deleted"; setup
# j to old, space selects it (cursor to inner), s, s, a/a would change it: not pressed; y shows
# the confirmation, y deletes.
out=$(keys 'y\nj ssyy\n')
conf=${out##*About to run}; conf=${conf%%==>*}
check eval 'printf "%s\n" "$conf" | grep -q "^Delete 1 item(s), about "'
check eval '[ "$(printf "%s\n" "$conf" | grep -c "rm -rf ")" -eq 1 ] && printf "%s\n" "$conf" | grep -q "rm -rf ~/src/old/node_modules$"'
check eval '[ ! -e "$T/src/old/node_modules" ] && [ -e "$T/src/inner/node_modules/a" ] && [ -e "$T/src/bare/.venv/a" ]'
cleanup

CASE="a after sorting selects every row"; setup
out=$(keys 'y\nsaq')
check eval 'printf "%s\n" "${out##*cacheback  }" | head -1 | grep -q "^5 selected, .*sorted by date"'
check eval '[ "$(frame "$out" | tr "\n" ,)" = "  xinner,  xold,  xlinked,> x.cache,  xbare," ]'
cleanup

CASE="nested build outputs, three links, a project at the home dir"; setup
f "$T/src/old/packages/x/node_modules/y" 10          # a newer nested node_modules: not a change
f "$T/src/old/packages/x/package.json" 10
stamp "$T/src/old" 202201010000; touch -t 202403031200 "$T/src/old/lib/x.js"
f "$T/src/tri/package.json" 10; f "$T/src/tri/node_modules/a" 1000000; stamp "$T/src/tri" 202101010000
ln "$T/src/tri/node_modules/a" "$T/src/tri/node_modules/b"; ln "$T/src/tri/node_modules/a" "$T/store/tri"
f "$T/node_modules/a" 10; f "$T/.config/app/state" 10  # ~ itself is no project: no date
f "$T/package.json" 10
out=$(cb -n); sec=${out#*=== Regenerable build outputs in project trees (top 30) ===}; sec=${sec%%===*}
check eval 'printf "%s\n" "$sec" | grep -q "~/src/old/node_modules, modified 2024-03-03 "'
check eval 'printf "%s\n" "$sec" | grep -q "~/src/tri/node_modules, modified 2021-01-01 .*; $(hs "$(kb "$T/store/tri")") more is hard-linked from elsewhere and stays)$"'
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$T" 2>&1)
check eval 'printf "%s\n" "$out" | grep -q "^ *[0-9.]*[KMG]  ~/node_modules  "'
cleanup

CASE="BSD stat and date (macOS)"; setup
# On GNU systems, stand-ins refuse the GNU forms and answer the BSD ones with the GNU tools; on
# macOS the real BSD tools run.
mkdir -p "$T/bsd"; gs=$(command -v stat); gd=$(command -v date)
if "$gs" -c %Y / >/dev/null 2>&1; then
  cat > "$T/bsd/stat" <<S
#!/bin/sh
[ "\$1" = -f ] || { echo "stat: illegal option -- c" >&2; exit 1; }
fmt=\$(printf '%s' "\$2" | sed 's/%m/%Y/; s/%l/%h/'); shift 2; exec "$gs" -c "\$fmt" "\$@"
S
  cat > "$T/bsd/date" <<S
#!/bin/sh
case \$1 in -d) echo "usage: date [-r seconds]" >&2; exit 1 ;; -r) n=\$2; shift 2; exec "$gd" -d "@\$n" "\$@" ;; esac
exec "$gd" "\$@"
S
  chmod +x "$T/bsd/stat" "$T/bsd/date"
fi
out=$(cd "$T" && HOME=$T CB_OS=mac NO_COLOR=1 PATH=$T/bsd:$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$T/src" 2>&1)
check eval 'printf "%s\n" "$out" | grep -q "~/src/old/node_modules, modified 2024-03-03 "'
check eval 'printf "%s\n" "$out" | grep -q "~/src/linked/node_modules, modified 2025-02-03 .*$(hs "$(kb "$T/store/v3/big")") more is hard-linked"'
cleanup

[ $fail -eq 0 ] && echo PASS
exit $fail
