#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016,SC2329,SC2034  # "~/..." is literal output; checks are eval strings that read the variables.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Project scan (-p) edge cases: the date belongs to the whole project, not to the folder above a
# nested build output or to folder times; each dir is listed once however the roots overlap or
# are spelled; links shared between listed dirs are told apart from links to a store; roots
# that are symlinks or missing; a du without -l (macOS 11) and BSD stat behind a shell function.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
E=$'\033'   # sed's \x1b is GNU only
fail=0
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
f() { mkdir -p "${1%/*}"; head -c "$2" /dev/urandom > "$1"; }
stamp() { find "$1" \( -name node_modules -o -name .git \) -prune -o -exec touch -t "$2" {} +; }
setup() { T=$(mktemp -d) || exit 1; mkdir -p "$T/bin"; }   # $ND (no docker) is on every PATH
cleanup() { rm -rf "$T"; }
run() { (cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$@" 2>&1); }
recs() { run "$CB" -t "$@" | awk -F'\t' '$2=="project"'; }
section() { local s=${1#*=== Regenerable build outputs in project trees (top 30) ===}; printf '%s\n' "${s%%===*}"; }
label() { printf '%s\n' "$1" | awk -F'\t' -v t="$2" '$4==t { print $5 }'; }

CASE="a nested build output is dated by its whole project"; setup
f "$T/src/rn/package.json" 10; f "$T/src/rn/src/App.tsx" 10; f "$T/src/rn/ios/Podfile" 10
f "$T/src/rn/android/build.gradle" 10
f "$T/src/rn/node_modules/a" 300000; f "$T/src/rn/ios/Pods/a" 300000; f "$T/src/rn/android/.gradle/a" 300000
stamp "$T/src/rn" 202301010000; touch -t 202510101010 "$T/src/rn/src/App.tsx"
f "$T/src/mono/.git/HEAD" 10; f "$T/src/mono/packages/a/package.json" 10; f "$T/src/mono/packages/b/x.ts" 10
f "$T/src/mono/packages/a/node_modules/a" 300000
stamp "$T/src/mono" 202201010000; touch -t 202509090909 "$T/src/mono/packages/b/x.ts"
r=$(recs -p "$T/src")
for d in rn/node_modules rn/ios/Pods rn/android/.gradle; do
  check eval 'label "$r" "$T/src/$d" | grep -q "^~/src/$d, modified 2025-10-10 - "'
done
check eval 'label "$r" "$T/src/mono/packages/a/node_modules" | grep -q ", modified 2025-09-09 - "'
cleanup

CASE="folder times, .DS_Store and a removed nested output are no change"; setup
f "$T/src/py/pyproject.toml" 10; f "$T/src/py/src/pkg/mod.py" 10; f "$T/src/py/.venv/lib/x" 300000
f "$T/src/py/.venv/pyvenv.cfg" 10
stamp "$T/src/py" 202201010000
f "$T/src/py/src/pkg/__pycache__/mod.pyc" 300000; f "$T/src/py/.DS_Store" 10
check eval 'label "$(recs -p "$T/src")" "$T/src/py/.venv" | grep -q ", modified 2022-01-01 - "'
rm -rf "$T/src/py/src/pkg/__pycache__"
check eval 'label "$(recs -p "$T/src")" "$T/src/py/.venv" | grep -q ", modified 2022-01-01 - "'
cleanup

CASE="du without -l (macOS 11 and older)"; setup
cat > "$T/bin/du" <<'S'
#!/bin/sh
for a; do case $a in -*l*) echo "du: illegal option -- l" >&2; exit 1 ;; esac; done
exec /usr/bin/du "$@"
S
chmod +x "$T/bin/du"
for i in 1 2 3; do f "$T/src/p$i/package.json" 10; f "$T/src/p$i/node_modules/a" $((i * 200000)); done
check eval '[ "$(recs -p "$T/src" | wc -l)" -eq 3 ]'
cleanup

CASE="overlapping roots and another spelling list each dir once"; setup
for i in $(seq 1 35); do f "$T/src/p$i/package.json" 10; f "$T/src/p$i/node_modules/a" $((i * 30000)); done
ln -s . "$T/alias"
for args in "-p $T/src -p $T/src" "-p $T/src -p $T/src/p35" "-p $T -p $T/src" "-p $T/src -p $T/alias/src"; do
  # shellcheck disable=SC2086  # the roots have no spaces
  r=$(recs $args)
  check eval '[ "$(printf "%s\n" "$r" | cut -f4 | sort | uniq -d)" = "" ] && [ "$(printf "%s\n" "$r" | wc -l)" -eq 30 ]'
  check eval 'printf "%s\n" "$r" | cut -f4 | grep -qx "$T/src/p6/node_modules"'
done
cleanup

CASE="links shared between listed dirs are not called links to elsewhere"; setup
f "$T/src/app/package.json" 10; f "$T/src/app/node_modules/big" 3000000
f "$T/src/app2/package.json" 10; mkdir -p "$T/src/app2/node_modules"; ln "$T/src/app/node_modules/big" "$T/src/app2/node_modules/big"
out=$(section "$(run "$CB" -n -q -m 1 -p "$T/src")")
check eval '[ "$(printf "%s\n" "$out" | grep -c "more is shared with other dirs listed here (freed when they are deleted too))$")" -eq 2 ]'
check eval '! printf "%s\n" "$out" | grep -q "from elsewhere"'
cleanup

CASE="no build output found: no row for the current dir"; setup
f "$T/docs/README.md" 300000
out=$(section "$(run "$CB" -n -q -m 1 -p "$T/docs")")
check eval '! printf "%s\n" "$out" | grep -Eq "^ +[0-9.]+[KMG]  "'
cleanup

CASE="a root that is a symlink is scanned"; setup
f "$T/ghq/src/app/package.json" 10; f "$T/ghq/src/app/node_modules/a" 300000; ln -s ghq/src "$T/lnk"
for root in "$T/lnk" "$T/lnk/"; do
  check eval 'recs -p "$root" | cut -f4 | grep -qx "$T/ghq/src/app/node_modules"'
done
cleanup

CASE="a missing root is reported and the next root is scanned whole"; setup
f "$T/src/b/Cargo.toml" 10; f "$T/src/b/target/a" 3000000; f "$T/src/a/package.json" 10; f "$T/src/a/node_modules/a" 2000000
out=$(section "$(run "$CB" -n -q -m 1 -p "$T/typo" -p "$T/src")")
check eval 'printf "%s\n" "$out" | grep -q "(not found: $T/typo)"'
check eval 'printf "%s\n" "$out" | grep -q "~/src/b/target, modified "'
check eval 'printf "%s\n" "$out" | grep -q "~/src/a/node_modules, modified "'
cleanup

CASE="a stat shell function does not pick the stat that runs"; setup
# The stat on PATH and the stat that BASH_ENV wraps in a function are of opposite flavors: on
# a GNU host the PATH one is BSD-like (refuses -c), on a BSD host (a Mac) it is GNU-like.
if command stat -c %Y / >/dev/null 2>&1; then
  cat > "$T/bin/stat" <<S
#!/bin/sh
[ "\$1" = -f ] || { echo "stat: illegal option -- c" >&2; exit 1; }
fmt=\$(printf '%s' "\$2" | sed 's/%m/%Y/; s/%l/%h/'); shift 2; exec $(command -v stat) -c "\$fmt" "\$@"
S
else
  cat > "$T/bin/stat" <<S
#!/bin/sh
[ "\$1" = -c ] || { echo "stat: invalid option -- 'f'" >&2; exit 1; }
fmt=\$(printf '%s' "\$2" | sed 's/%Y/%m/; s/%h/%l/'); shift 2; exec $(command -v stat) -f "\$fmt" "\$@"
S
fi
chmod +x "$T/bin/stat"; printf 'stat() { %s "$@"; }\n' "$(command -v stat)" > "$T/env.sh"
f "$T/src/app/package.json" 10; f "$T/src/app/node_modules/a" 300000; stamp "$T/src/app" 202402020000
check eval 'label "$(BASH_ENV=$T/env.sh recs -p "$T/src")" "$T/src/app/node_modules" | grep -q ", modified 2024-02-02 - "'
cleanup

CASE="80 columns: the date and the keys stay visible"; setup
f "$T/src/a-rather-long-project-name/with/a/deep/path/package.json" 10
f "$T/src/a-rather-long-project-name/with/a/deep/path/node_modules/a" 300000
stamp "$T/src/a-rather-long-project-name" 202403030000
out=$(printf 'y\nq' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1))
frame=${out##*cacheback  }
check eval 'printf "%s\n" "$frame" | sed -n 2p | sed "s/$E\[K//" | awk "{ exit length(\$0) > 80 }"'
check eval 'printf "%s\n" "$frame" | sed -n 2p | grep -q "q quit"'
check eval 'printf "%s\n" "$frame" | grep "a-rather-long" | sed "s/$E\[K//" | grep -q "2024-03-03"'
cleanup

CASE="selected before one sort: the confirmation shows those items, sizes and commands"; setup
f "$T/.cache/unknownapp/a" 5000000; f "$T/.local/share/Trash/files/x" 1300000
f "$T/src/app/package.json" 10; f "$T/src/app/node_modules/a" 2000000
# Size order: .cache, app, Trash. s (date order: app, then undated by size: .cache, Trash) keeps
# the cursor on .cache; j to Trash, space selects it (the last row: the cursor stays), k back to
# .cache, space, y.
out=$(printf 'y\nsj k y\nn\nq' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1))
conf=${out##*About to run (sizes as of the scan):}; conf=${conf%%\[y/N\]*}
hs() { awk -v k="$1" 'BEGIN{ if (k>=1048576) printf "%.1fG", k/1048576; else if (k>=1024) printf "%.0fM", k/1024; else printf "%dK", k }'; }
c=$(du -sk "$T/.cache/unknownapp" | cut -f1); t=$(du -sk "$T/.local/share/Trash" | cut -f1)
want=$(printf '  %7s  %s\n  %7s  %s\n\nDelete 2 item(s), about %s? ' "$(hs "$c")" "rm -rf ~/.cache/unknownapp" \
  "$(hs "$t")" "find ~/.local/share/Trash -mindepth 1 -delete" "$(hs $((c + t)))")
check eval '[ "$(printf "%s" "$conf" | sed "1d")" = "$want" ]'
cleanup

CASE="a dir name that looks like a date note is not the row's date"; setup
f "$T/src/x, modified 2019-01-01 - y/.venv/a" 300000     # nothing beside it: no date
f "$T/src/x, modified 2019-01-01 - y/.venv/pyvenv.cfg" 10
f "$T/src/app/package.json" 10; f "$T/src/app/node_modules/a" 200000; stamp "$T/src/app" 202404040000
out=$(printf 'y\nsq' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1))
rows=$(printf '%s\n' "${out##*cacheback  }" | grep -o '~/src/[a-z]*' | tr '\n' ' ')
check eval '[ "$rows" = "~/src/app ~/src/x " ]'
cleanup

CASE="dirs that only link to a store do not push out a dir that frees space"; setup
for i in $(seq 1 31); do
  f "$T/store/s$i" 1000000; f "$T/src/p$i/package.json" 10; mkdir -p "$T/src/p$i/node_modules"
  ln "$T/store/s$i" "$T/src/p$i/node_modules/big"
done
f "$T/src/real/package.json" 10; f "$T/src/real/node_modules/a" 900000
check eval 'recs -p "$T/src" | cut -f4 | grep -qx "$T/src/real/node_modules"'
cleanup

CASE="-p ~ with a dotfiles repository in ~ still dates projects"; setup
f "$T/.git/HEAD" 10; f "$T/package.json" 10
f "$T/src/a/package.json" 10; f "$T/src/a/node_modules/x" 300000; stamp "$T/src/a" 202401010000
check eval 'label "$(recs -p "$T")" "$T/src/a/node_modules" | grep -q ", modified 2024-01-01 - "'
cleanup

CASE="nothing found: du does not measure the current dir"; setup
printf '#!/bin/sh\necho "du $*" >> "%s/du.log"\nexec %s "$@"\n' "$T" "$(command -v du)" > "$T/bin/du"; chmod +x "$T/bin/du"
f "$T/docs/README.md" 300000
run "$CB" -n -q -m 1 -p "$T/docs" > /dev/null
check eval '! grep -Eq "^du -sk[l]?$" "$T/du.log"'
cleanup

CASE="a root inside a found build output is not counted twice"; setup
f "$T/src/a/package.json" 10; f "$T/src/a/node_modules/x/node_modules/y" 300000; f "$T/src/a/node_modules/z" 300000
f "$T/src/a/node_modules/x/package.json" 10   # x/node_modules is one too: left out as inside a/node_modules
r=$(recs -p "$T/src" -p "$T/src/a/node_modules/x")
check eval '[ "$(printf "%s\n" "$r" | cut -f4)" = "$T/src/a/node_modules" ]'
cleanup

CASE="a symlink root is not dated by the dirs above its target"; setup
f "$T/work/package.json" 10; f "$T/work/notes.txt" 10
f "$T/work/src/p/package.json" 10; f "$T/work/src/p/node_modules/a" 300000
stamp "$T/work" 202201010000; touch -t 202511110000 "$T/work/notes.txt"; ln -s work/src "$T/src"
check eval 'label "$(recs -p "$T/src")" "$T/work/src/p/node_modules" | grep -q ", modified 2022-01-01 - "'
cleanup

CASE="a parent and a child of the same size (APFS dirs take no blocks) are not both taken"; setup
# Like APFS: directories take 0 blocks, so a dir holding only another dir has its size. BSD du
# has no --apparent-size; there (a Mac) the real du on APFS already counts dirs as 0 blocks.
A=; command du --apparent-size -B1K -s /dev/null >/dev/null 2>&1 && A='--apparent-size -B1K'
printf '#!/bin/sh\nexec %s %s "$@"\n' "$(command -v du)" "$A" > "$T/bin/du"
chmod +x "$T/bin/du"
f "$T/src/a/package.json" 10; f "$T/src/a/node_modules/x/node_modules/y" 300000
: > "$T/src/a/node_modules/x/package.json"   # x/node_modules is one too; empty: the sizes stay equal
r=$(recs -p "$T/src" -p "$T/src/a/node_modules/x")
check eval '[ "$(printf "%s\n" "$r" | grep -c .)" -eq 1 ]'
cleanup

CASE="a root with glob characters above a home named like a build output"; setup
H2="$T/w[1]*/target/me"; mkdir -p "$H2/src/a/node_modules"; head -c 300000 /dev/urandom > "$H2/src/a/node_modules/a"
echo '{}' > "$H2/src/a/package.json"
: > "$T/w[1]*/Cargo.toml"   # the home's target would pass as a build output: it is kept as above ~
out=$(cd "$H2" && HOME=$H2 CB_OS=linux NO_COLOR=1 PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$T/w[1]*" 2>&1)
check eval '! section "$out" | grep -qF -- "-> rm -rf $T/w[1]*/target "'
check eval 'section "$out" | grep -q "~/src/a/node_modules"'
cleanup

CASE="a symlink root outside ~ is dated"; setup
O=$(mktemp -d) || exit 1
f "$O/proj/package.json" 10; f "$O/proj/node_modules/a" 300000; stamp "$O/proj" 202303030000; ln -s "$O/proj" "$T/lnk"
check eval 'section "$(run "$CB" -n -q -m 1 -p "$T/lnk")" | grep -q "node_modules, modified 2023-03-03 "'
rm -rf "$O"; cleanup

CASE="with a date column, labels do not repeat the date"; setup
f "$T/src/app/package.json" 10; f "$T/src/app/node_modules/a" 300000; stamp "$T/src/app" 202404040000
out=$(printf 'y\nq' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1))
row=$(printf '%s\n' "${out##*cacheback  }" | grep '~/src/app/node_modules')
check eval '[ "$(printf "%s\n" "$row" | grep -o 2024-04-04 | grep -c .)" -eq 1 ]'
check eval 'printf "%s\n" "$row" | grep -q "2024-04-04  ~/src/app/node_modules - then "'
cleanup

[ $fail -eq 0 ] && echo PASS
exit $fail
