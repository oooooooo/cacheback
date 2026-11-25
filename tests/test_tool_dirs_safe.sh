#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016  # "~/..." is literal cacheback output; stubs hold literal $ variables.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Tool data never passes for project build output: -p ~ skips the hidden dirs at the top of
# $HOME (Gradle distributions, global npm packages per Node version), while projects are still
# found, also when -p names a hidden dir itself. A printed cache command targets exactly its
# path when XDG_CACHE_HOME contains a space.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
fail=0
# The home dir sits one level down, so the root above it is this sandbox, not the shared /tmp
# (whose other projects pushed these out of the top 30).
# Without the sandbox, HOME would be /home, a real dir that the select-all checklist below accepts.
P=$(mktemp -d) || exit 1; trap 'rm -rf "$P"' EXIT; T=$P/home; mkdir "$T" || exit 1
mk() { mkdir -p "$1"; head -c 300000 /dev/urandom > "$1/a"; }
# Every dir named like a build output gets what shows it is one (the scan offers it only then),
# so the dirs that must stay out are kept out by the protection under test, not by a missing
# marker. An npm prefix (X/lib/node_modules) stays without lib/package.json, as installed; a
# node_modules with a package.json at X/app, outside lib/, is kept out by the tool dir alone.
built() { # dir named like a build output
  local p=${1%/*}
  case ${1##*/} in
    __pycache__) mkdir -p "$1"; head -c 300000 /dev/urandom > "$1/a.pyc" ;;   # compiled files only
    *) mk "$1" ;;
  esac
  case ${1##*/} in
    node_modules) case $p in
        */lib) mk "${p%/lib}/app/node_modules"; echo '{}' > "${p%/lib}/app/package.json" ;;
        *) echo '{}' > "$p/package.json" ;;
      esac ;;
    target) : > "$p/Cargo.toml" ;;
    .dart_tool) : > "$p/pubspec.yaml" ;;
    .gradle) : > "$p/settings.gradle" ;;
  esac
}
fixture() {
  mk "$T/.gradle/wrapper/dists/gradle-7.0"; mk "$T/.nvm/versions/node/v18.0.0/lib/node_modules/npm"
  built "$T/Library/Android/sdk/x/node_modules"; built "$T/Android/Sdk/x/node_modules"
  built "$T/src/app/node_modules"; built "$T/src/app/.gradle"; built "$T/.work/app/node_modules"
  printf 'org.gradle.jvmargs=-Xmx4g\n' > "$T/.gradle/gradle.properties"
  : > "$T/build.gradle"   # ~/.gradle would pass as a build output: only the pruning of ~'s hidden dirs keeps it out
}
fixture
cb() { (cd "$T" && HOME=$T CB_OS=mac NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" "$@" 2>/dev/null); }
# The same scan however the home dir is spelled, and from a root above it.
for root in "$T" "$T/" "$T//" "$T/." "." "$(dirname "$T")"; do
  targets=$(cb -t -p "$root" | awk -F'\t' '$2=="project"{print $4}')
  for want in "$T/src/app/node_modules" "$T/src/app/.gradle"; do
    printf '%s\n' "$targets" | grep -qx -- "$want" || { echo "FAIL: -p $root: project dir not offered: $want"; fail=1; }
  done
  # Nothing under the hidden dirs, ~/Library or ~/Android, not only the dirs made here.
  printf '%s\n' "$targets" | grep -F -e "$T/." -e "$T/Library/" -e "$T/Android/" |
    grep -v -e "^$T/\./" -e "^$T/\.\./" | grep -q . && { echo "FAIL: -p $root: tool dir offered:" \
    "$(printf '%s\n' "$targets" | grep -F -e "$T/." -e "$T/Library/" -e "$T/Android/" | head -1)"; fail=1; }
done
out=$(cb -q -p "$T")
sec=${out#*=== Regenerable build outputs in project trees (top 30) ===}; sec=${sec%%===*}
printf '%s\n' "$sec" | grep -q '~/src/app/node_modules' || { echo "FAIL: report lists no project"; fail=1; }
printf '%s\n' "$sec" | grep -Eq '~/(\.|Library/|Android/)' && { echo "FAIL: report lists a tool dir as build output"; fail=1; }
# The home dir reached by another spelling: through a symlink above it (~/up -> ..), as a symlink
# root, or with HOME itself a symlink and -p naming the real dir. Its tool dirs stay out of the
# report and the checklist; select-all deletes the project's output and nothing of ~/.gradle.
ln -s .. "$T/up"; ln -s "$T" "$P/alias"
for spec in "$T|$T/up/home" "$T|$P/alias" "$P/alias|$T" "$P/alias|$P/alias/up/home"; do
  h=${spec%%|*}; root=${spec#*|}; fixture
  rep=$(cd "$T" && HOME=$h CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$root" 2>&1)
  sec=${rep#*=== Regenerable build outputs in project trees (top 30) ===}; sec=${sec%%===*}
  printf '%s\n' "$sec" | grep -Eq '(~|/home)/(\.gradle|\.nvm|Library|Android)[/ ]' &&
    { echo "FAIL: HOME=$h -p $root: report lists a tool dir:"; printf '%s\n' "$sec" | grep -E 'gradle|nvm|Library|Android' | head -2; fail=1; }
  printf 'y\nayy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$h CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$root" >/dev/null 2>&1)
  [ -e "$T/.gradle/gradle.properties" ] && [ -e "$T/.gradle/wrapper/dists/gradle-7.0/a" ] &&
    [ -e "$T/.nvm/versions/node/v18.0.0/lib/node_modules/npm/a" ] && [ -e "$T/Library/Android/sdk/x/node_modules/a" ] &&
    [ -e "$T/Android/Sdk/x/node_modules/a" ] && [ -e "$T/.work/app/node_modules/a" ] || { echo "FAIL: HOME=$h -p $root: the checklist deleted a tool dir"; fail=1; }
  [ ! -e "$T/src/app/node_modules" ] || { echo "FAIL: HOME=$h -p $root: the project's node_modules was not deleted"; fail=1; }
done
rm "$T/up"; fixture
# macOS: a home dir named with capitals, scanned from above. Its tool dirs stay out of the records.
M="$P/Mac/Home"; mkdir -p "$M/.gradle/wrapper/dists/x" "$M/src/a/node_modules"
echo '{}' > "$M/src/a/package.json"; : > "$M/build.gradle"
head -c 300000 /dev/urandom > "$M/.gradle/wrapper/dists/x/a"; head -c 300000 /dev/urandom > "$M/src/a/node_modules/a"
for root in "$P/Mac" "$M"; do
  t=$(cd "$M" && HOME=$M CB_OS=mac PATH=$ND:/usr/bin:/bin "$CB" -t -p "$root" 2>/dev/null | awk -F'\t' '$2=="project"{print $4}')
  printf '%s\n' "$t" | grep -qx "$M/src/a/node_modules" || { echo "FAIL: mac -p $root: project not offered"; fail=1; }
  printf '%s\n' "$t" | grep -q "^$M/\.gradle" && { echo "FAIL: mac -p $root: ~/.gradle offered"; fail=1; }
done
# A root spelled with a leading // is the same dir: the tool dirs stay out of the report too
# (printed rm commands are run by hand), and the project is offered.
rep=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "/$P" 2>&1)
sec=${rep#*=== Regenerable build outputs in project trees (top 30) ===}; sec=${sec%%===*}
printf '%s\n' "$sec" | grep -Eq '(~|/home)/(\.gradle|\.nvm|Library|Android)[/ ]' && { echo "FAIL: -p //: report lists a tool dir"; fail=1; }
cb -t -p "/$P" | awk -F'\t' '$2=="project"{print $4}' | grep -qx "$T/src/app/node_modules" ||
  { echo "FAIL: -p //: project not offered"; fail=1; }
# A home dir, or a dir above it, named like a build output (target, Pods) is never a row: its
# printed rm -rf would delete the home dir.
for h in "$P/w/target" "$P/w/target/me"; do
  mkdir -p "$h/src/a/node_modules"; head -c 300000 /dev/urandom > "$h/src/a/node_modules/a"
  echo '{}' > "$h/src/a/package.json"
  : > "$P/w/Cargo.toml"   # $P/w/target passes as a build output: only being ~ or above it keeps it out
  rep=$(cd "$h" && HOME=$h CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$P/w" 2>&1)
  sec=${rep#*=== Regenerable build outputs in project trees (top 30) ===}; sec=${sec%%===*}
  printf '%s\n' "$sec" | grep -Eq -- "-> rm -rf ($P/w/target|~)( |\$)" && { echo "FAIL: HOME=$h: the home dir or a dir above it is a row"; fail=1; }
  printf '%s\n' "$sec" | grep -q '~/src/a/node_modules' || { echo "FAIL: HOME=$h: project not listed"; fail=1; }
done
rm -rf "$P/w"
# Tool dirs named with -p are not scanned either: what they hold is installed (global npm
# packages per Node version, Go modules, conda envs, editor servers), not a project's output.
for d in .nvm/versions/node/v20/lib/node_modules .volta/tools/image/node/20/lib/node_modules \
    .config/yarn/global/node_modules .local/share/pnpm/global/5/node_modules go/pkg/mod/x/node_modules \
    miniconda3/pkgs/x/node_modules .vscode-server/extensions/x/node_modules .cargo/registry/x/target; do
  built "$T/$d"
  r=${d%%/*}; [ "$r" = go ] && r=go/pkg
  t=$(cb -t -p "$T/$r" | awk -F'\t' '$2=="project"{print $4}')
  [ -z "$t" ] || { echo "FAIL: -p ~/$r offers: $t"; fail=1; }
  t=$(cb -t -p "$T/$d/.." | awk -F'\t' '$2=="project"{print $4}')
  [ -z "$t" ] || { echo "FAIL: -p ~/$d/.. offers: $t"; fail=1; }
done
# Hidden tool dirs missed at first (npm's documented prefix, fnm, VSCodium, Flatpak, ...), named
# with -p, and tool places outside hidden dirs found by -p ~ (n, ~/opt/anaconda3, micromamba).
for d in .npm-global/lib/node_modules .npm-packages/lib/node_modules .fnm/node-versions/v20/installation/lib/node_modules \
    .vscode-oss/extensions/x/node_modules .linuxbrew/lib/node_modules .codeium/windsurf/x/node_modules \
    .virtualenvs/x/lib/__pycache__ .var/app/x/node_modules .pixi/envs/x/node_modules .mamba/pkgs/x/__pycache__ \
    .jdks/x/target .fvm/versions/3/.dart_tool .kiro/extensions/x/node_modules .trae/extensions/x/node_modules \
    .positron/extensions/x/node_modules; do
  built "$T/$d"; r=${d%%/*}
  t=$(cb -t -p "$T/$r" | awk -F'\t' '$2=="project"{print $4}')
  [ -z "$t" ] || { echo "FAIL: -p ~/$r offers: $t"; fail=1; }
done
for d in n/lib/node_modules opt/anaconda3/pkgs/x/__pycache__ micromamba/envs/x/lib/node_modules \
    fvm/versions/3/.dart_tool snap/code/x/node_modules; do built "$T/$d"; done
t=$(cb -t -p "$T" | awk -F'\t' '$2=="project"{print $4}')
printf '%s\n' "$t" | grep -E "^$T/(n|opt|micromamba|fvm|snap)/" && { echo "FAIL: -p ~ offers tool places above"; fail=1; }
printf '%s\n' "$t" | grep -qx "$T/src/app/node_modules" || { echo "FAIL: -p ~ no longer offers the project"; fail=1; }
# A tool dir that is a symlink (dotfiles, or a disk outside ~), or moved by its environment
# variable, is a tool dir too: by -p ~ or named, nothing inside it is offered or printed.
mkdir -p "$T/dotfiles" "$P/outside"
built "$T/dotfiles/nvm/versions/node/v20/lib/node_modules"; rm -rf "$T/.nvm"; ln -s dotfiles/nvm "$T/.nvm"
built "$P/outside/cargo/registry/x/target"; ln -s "$P/outside/cargo" "$T/.cargo-link"
rm -rf "$T/.cargo"; ln -s "$P/outside/cargo" "$T/.cargo"
for root in "$T" "$T/.nvm" "$T/.cargo"; do
  t=$(cb -t -p "$root" | awk -F'\t' '$2=="project"{print $4}')
  printf '%s\n' "$t" | grep -E "/dotfiles/nvm/|/outside/cargo/|/\.nvm/|/\.cargo/" && { echo "FAIL: symlinked tool dir offered (-p $root)"; fail=1; }
  rep=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$root" 2>&1)
  printf '%s\n' "$rep" | grep -E -- "-> rm -rf .*(\.nvm|\.cargo|dotfiles/nvm|outside/cargo)/" && { echo "FAIL: symlinked tool dir printed (-p $root)"; fail=1; }
done
rm "$T/.cargo-link"
built "$T/dev/pkg/mod/x@v1/web/node_modules"; built "$T/dev2/pkg/mod/y@v1/node_modules"
built "$T/nodes/versions/node/v18/lib/node_modules"; built "$T/rust/registry/src/x/target"
# N_PREFIX=~ (n installs into ~/bin and ~/lib) must not hide every project.
t=$(cd "$T" && GOPATH="$T/dev:$T/dev2" NVM_DIR=$T/nodes CARGO_HOME=$T/rust N_PREFIX=$T HOME=$T CB_OS=linux PATH=$ND:/usr/bin:/bin \
  "$CB" -t -p "$T" 2>/dev/null | awk -F'\t' '$2=="project"{print $4}')
printf '%s\n' "$t" | grep -E "^$T/(dev|dev2)/pkg/|^$T/nodes/|^$T/rust/" && { echo "FAIL: a tool dir moved by its variable is offered"; fail=1; }
printf '%s\n' "$t" | grep -qx "$T/src/app/node_modules" || { echo "FAIL: variables hid the project"; fail=1; }
# Node itself installed outside the known dirs (n with N_PREFIX, emsdk): bin/node next to
# lib/node_modules marks an install; emsdk is a tool dir.
mk "$T/n2/lib/node_modules"; mkdir -p "$T/n2/bin"; : > "$T/n2/bin/node"
mkdir -p "$T/emsdk/.git"; mk "$T/emsdk/node/22.16.0_64bit/lib/node_modules"; mk "$T/emsdk/upstream/emscripten/node_modules"
echo '{}' > "$T/emsdk/upstream/emscripten/package.json"   # as in emsdk: only being a tool dir keeps it out
t=$(cb -t -p "$T" | awk -F'\t' '$2=="project"{print $4}')
printf '%s\n' "$t" | grep -E "^$T/(n2|emsdk)/" && { echo "FAIL: an installed Node's packages are offered"; fail=1; }
# npm's prefix set in .npmrc (no bin/node, no variable): lib/node_modules without lib/package.json
# is an install. A project whose lib/ has package.json, and a bin/node dir, stay offered.
mk "$T/npm-global/lib/node_modules/tsc"
mkdir -p "$T/w/p2/bin/node" "$T/w/p2/lib"; echo '{}' > "$T/w/p2/lib/package.json"; mk "$T/w/p2/lib/node_modules"
# emsdk anywhere: emsdk.py marks it; its emscripten node_modules is needed by emcc.
mkdir -p "$T/tools/emsdk"; : > "$T/tools/emsdk/emsdk.py"; mk "$T/tools/emsdk/upstream/emscripten/node_modules"
echo '{}' > "$T/tools/emsdk/upstream/emscripten/package.json"
t=$(cb -t -p "$T" | awk -F'\t' '$2=="project"{print $4}')
printf '%s\n' "$t" | grep -E "^$T/(npm-global|tools)/" && { echo "FAIL: an npm prefix or emsdk is offered"; fail=1; }
printf '%s\n' "$t" | grep -qx "$T/w/p2/lib/node_modules" || { echo "FAIL: a project's lib/node_modules is hidden"; fail=1; }
# A root inside an npm prefix: a global package's own node_modules, next to its package.json,
# passes as a build output; the prefix above it keeps it out.
mk "$T/npm-global/lib/node_modules/tsc/node_modules"; echo '{}' > "$T/npm-global/lib/node_modules/tsc/package.json"
mk "$T/n2/lib/node_modules/corepack/node_modules"; echo '{}' > "$T/n2/lib/node_modules/corepack/package.json"
t=$(cb -t -p "$T/npm-global/lib/node_modules/tsc" -p "$T/n2/lib/node_modules/corepack" | awk -F'\t' '$2=="project"{print $4}')
[ -z "$t" ] || { echo "FAIL: a package inside an npm prefix is offered: $t"; fail=1; }
# Naming a tool dir says why nothing is listed.
rep=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 -p "$T/.gradle" -p "$T/src" 2>&1)
printf '%s\n' "$rep" | grep -q "(skipped: ~/.gradle is a tool dir: installed tools are not offered)" ||
  { echo "FAIL: no note for a named tool dir"; fail=1; }
printf '%s\n' "$rep" | grep -q "~/src/app/node_modules" || { echo "FAIL: the next root was not scanned"; fail=1; }
rm -rf "${T:?}/npm-global" "$T/w" "$T/tools"
rm -rf "${T:?}/dev" "$T/dev2" "$T/nodes" "$T/rust" "$T/n2" "$T/emsdk" "$T/dotfiles" "$T/.nvm" "$T/.cargo"; fixture
# A hidden dir named with -p is scanned as asked.
cb -t -p "$T/.work" | awk -F'\t' '$2=="project"{print $4}' | grep -qx "$T/.work/app/node_modules" ||
  { echo "FAIL: project under an explicitly named hidden dir not offered"; fail=1; }

# XDG_CACHE_HOME with a space: the printed Homebrew command removes exactly that dir.
X="$T/cache dir"; mk "$X/Homebrew"; head -c 1100000 /dev/urandom > "$X/Homebrew/b"
out=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1)
line=$(printf '%s\n' "$out" | grep -F 'Homebrew' | grep -F -- '-> rm -rf ' | head -1)
args=${line#*-> rm -rf }
[ -n "$line" ] || { echo "FAIL: no rm line for the Homebrew cache"; fail=1; }
got=$(cd "$T" && HOME=$T bash --norc -c "printf '%s\n' $args" 2>&1)
[ "$got" = "$X/Homebrew" ] || { echo "FAIL: printed command reads as '$got'"; fail=1; }
tsv=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -m 1)
printf '%s\n' "$tsv" | awk -F'\t' -v t="$X/Homebrew" '$3=="delete" && $4==t' | grep -q . || { echo "FAIL: no delete record for the Homebrew cache"; fail=1; }
# A home dir whose name has glob characters is matched literally.
G="$T/h[1]*"; mk "$G/.gradle/wrapper/dists/gradle-7.0"; built "$G/src/app/node_modules"; : > "$G/build.gradle"
targets=$(cd "$G" && HOME=$G CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -p "$G" 2>/dev/null | awk -F'\t' '$2=="project"{print $4}')
printf '%s\n' "$targets" | grep -qxF -- "$G/src/app/node_modules" || { echo "FAIL: glob home: project not offered"; fail=1; }
printf '%s\n' "$targets" | grep -qxF -- "$G/.gradle" && { echo "FAIL: glob home: ~/.gradle offered"; fail=1; }
rm -rf "$G"

# A note after a printed cache command is never read as more paths to delete.
mk "$X/ms-playwright"; head -c 1100000 /dev/urandom > "$X/ms-playwright/b"
out=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1)
line=$(printf '%s\n' "$out" | grep -F -- '-> rm -rf ' | grep -F 'ms-playwright' | head -1)
got=$(cd "$T" && HOME=$T bash --norc -c "rm() { printf '%s\n' \"\$@\"; }; ${line#*-> }" 2>/dev/null)
[ -n "$line" ] || { echo "FAIL: no rm line for ms-playwright"; fail=1; }
# Pasted whole, the note "(if unused)" is a syntax error: nothing runs, which is fine too.
[ -z "$got" ] || [ "$got" = "$(printf '%s\n' -rf "$X/ms-playwright")" ] || { echo "FAIL: playwright command removes: $got"; fail=1; }

# The checklist deletes exactly the Homebrew cache under the spaced dir; a rescan no longer finds it.
mkdir -p "$T/cache"; touch "$T/cache/keep" "$T/dir"
out=$(printf 'y\nayy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T XDG_CACHE_HOME=$X CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
[ ! -e "$X/Homebrew" ] || { echo "FAIL: checklist left the Homebrew cache"; fail=1; }
[ -e "$T/cache/keep" ] && [ -e "$T/dir" ] && [ -d "$X" ] || { echo "FAIL: checklist removed a neighbour of the spaced path"; fail=1; }
tsv=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -m 1)
printf '%s\n' "$tsv" | grep -qF "$X/Homebrew" && { echo "FAIL: rescan still offers the Homebrew cache"; fail=1; }

[ $fail -eq 0 ] && echo PASS
exit $fail
