#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2088,SC2329,SC2034  # checks are eval strings; "~/..." is literal output.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
# -p offers a dir named like a build output only when it shows it is one: the project file it
# is built from sits next to it (target next to Cargo.toml), or it marks itself (a CACHEDIR.TAG,
# a venv's pyvenv.cfg, a __pycache__ of .pyc files only). A dir that fails is searched further
# (docs/target/app/node_modules), except inside an app bundle or an npm prefix: those hold
# installed apps and tools, whatever files sit next to their node_modules.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
fail=0
CASE=""
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
T=$(mktemp -d) || exit 1; trap 'rm -rf "$T"' EXIT
mk() { mkdir -p "$1"; head -c 300000 /dev/urandom > "$1/a"; }
put() { mkdir -p "${1%/*}"; printf '%s' "${2:-x}" > "$1"; }   # file [content]
TAG='Signature: 8a477f597d28d172789f06886806bc55'
recs() { (cd "$T" && HOME=$T CB_OS=${OS:-linux} NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -t -m 1 "$@" 2>/dev/null) |
  awk -F'\t' '$2=="project"{print $4}'; }
S=$T/src
# Offered: each name with each way it shows it is a build output.
mk "$S/js/node_modules"; put "$S/js/package.json" '{}'
mk "$S/deno/node_modules"; put "$S/deno/deno.jsonc" '{}'
mk "$S/pnpmroot/node_modules"; put "$S/pnpmroot/pnpm-workspace.yaml" 'packages: []'
mk "$S/rs/target"; put "$S/rs/Cargo.toml" '[package]'
mk "$S/mvn/target"; put "$S/mvn/pom.xml" '<project/>'
mk "$S/scala/target"; put "$S/scala/build.sbt" ''
mk "$S/tagged/target"; put "$S/tagged/target/CACHEDIR.TAG" "$TAG"$'\n# cargo\n'   # CARGO_TARGET_DIR
mk "$S/nx/.next"; put "$S/nx/next.config.mjs" ''
mk "$S/tb/.turbo"; put "$S/tb/turbo.json" '{}'
mk "$S/pc/.parcel-cache"; put "$S/pc/package.json" '{}'
mk "$S/py/.pytest_cache"; put "$S/py/.pytest_cache/CACHEDIR.TAG" "$TAG"
mk "$S/py/.venv"; put "$S/py/.venv/pyvenv.cfg" 'home = /usr/bin'
mkdir -p "$S/py/pkg/__pycache__"; head -c 300000 /dev/urandom > "$S/py/pkg/__pycache__/m.cpython-312.pyc"
mk "$S/gr/.gradle"; put "$S/gr/settings.gradle.kts" ''
mk "$S/fl/.dart_tool"; put "$S/fl/pubspec.yaml" 'name: x'
mk "$S/rn/ios/Pods"; put "$S/rn/ios/Podfile" ''
mk "$S/deno2/node_modules"; put "$S/deno2/deno.json" '{}'
mk "$S/nx2/.next"; put "$S/nx2/package.json" '{}'
for c in js cjs ts; do mk "$S/nx-$c/.next"; put "$S/nx-$c/next.config.$c" ''; done
mk "$S/tb2/.turbo"; put "$S/tb2/package.json" '{}'
mk "$S/py/.mypy_cache"; put "$S/py/.mypy_cache/CACHEDIR.TAG" "$TAG"
mk "$S/py/.ruff_cache"; put "$S/py/.ruff_cache/CACHEDIR.TAG" "$TAG"
mkdir -p "$S/py/mac/__pycache__"; head -c 300000 /dev/urandom > "$S/py/mac/__pycache__/m.pyc"; put "$S/py/mac/__pycache__/.DS_Store"
for g in settings.gradle build.gradle build.gradle.kts gradlew; do mk "$S/gr-$g/.gradle"; put "$S/gr-$g/$g" ''; done
mk "$S/rn2/ios/Pods"; put "$S/rn2/ios/Podfile.lock" ''
# Not offered: nothing shows it is a build output.
mk "$S/docs/target"
mk "$S/loose/node_modules"
mk "$S/novenv/.venv"
mkdir -p "$S/mixed/__pycache__"; head -c 300000 /dev/urandom > "$S/mixed/__pycache__/m.pyc"; put "$S/mixed/__pycache__/notes.txt"
mkdir -p "$S/deep/__pycache__/sub"; head -c 300000 /dev/urandom > "$S/deep/__pycache__/sub/m.pyc"
mk "$S/untagged/.mypy_cache"
mk "$S/badtag/.mypy_cache"; put "$S/badtag/.mypy_cache/CACHEDIR.TAG" 'Signature: 0000'
mk "$S/linktag/target"; put "$T/elsewhere/TAG" "$TAG"; ln -s "$T/elsewhere/TAG" "$S/linktag/target/CACHEDIR.TAG"
mk "$S/bak/.next"; put "$S/bak/next.config.js.bak" ''
mk "$S/pkgdir/node_modules"; mkdir -p "$S/pkgdir/package.json"   # a dir, not a file
mkdir -p "$S/hidden/__pycache__"; head -c 300000 /dev/urandom > "$S/hidden/__pycache__/m.pyc"; put "$S/hidden/__pycache__/.notes"
mkdir -p "$S/pyclink/__pycache__"; head -c 300000 /dev/urandom > "$T/elsewhere/m.pyc"; ln -s "$T/elsewhere/m.pyc" "$S/pyclink/__pycache__/m.pyc"
mkdir -p "$S/pycdir/__pycache__/x.pyc"; head -c 300000 /dev/urandom > "$S/pycdir/__pycache__/x.pyc/a"
# Another name's project file does not count.
mk "$S/jst/target"; put "$S/jst/package.json" '{}'
mk "$S/pyproj/.venv"; mk "$S/pyproj/.mypy_cache"; mk "$S/pyproj/.pytest_cache"; mk "$S/pyproj/.ruff_cache"; put "$S/pyproj/pyproject.toml" ''
mkdir -p "$S/setup/__pycache__"; head -c 300000 /dev/urandom > "$S/setup/__pycache__/m.pyc"; put "$S/setup/__pycache__/m.py"; put "$S/setup/setup.py" ''
mk "$S/tbn/.next"; put "$S/tbn/turbo.json" '{}'
mk "$S/podjs/Pods"; mk "$S/podjs/.gradle"; mk "$S/podjs/.dart_tool"; mk "$S/podjs/.turbo"; put "$S/podjs/Cargo.toml" ''
mk "$S/nopc/.parcel-cache"
# A node_modules or .venv that fails holds installed packages: not searched.
mk "$S/loose/node_modules/pkg/node_modules"; put "$S/loose/node_modules/pkg/package.json" '{}'
mkdir -p "$S/novenv/.venv/lib/site-packages/m/__pycache__"; head -c 300000 /dev/urandom > "$S/novenv/.venv/lib/site-packages/m/__pycache__/m.pyc"
# One that passes is not searched either: its packages' node_modules are not rows of their own.
mk "$S/js/node_modules/dep/node_modules"; put "$S/js/node_modules/dep/package.json" '{}'
# An npm prefix below the root.
mk "$S/np/lib/node_modules/tool/node_modules"; put "$S/np/lib/node_modules/tool/package.json" '{}'
# A target that fails holding an app bundle.
mk "$S/docs3/target/Bar.app/Contents/Resources/app/node_modules"; put "$S/docs3/target/Bar.app/Contents/Resources/app/package.json" '{}'
put "$S/docs3/target/Bar.app/Contents/Info.plist" '<plist/>'
# Searched further: a dir that fails holds a project.
mk "$S/docs2/target/app/node_modules"; put "$S/docs2/target/app/package.json" '{}'; put "$S/docs2/target/index.md"
# App bundles and npm prefixes: never, also when a root is inside one.
mk "$S/Foo.app/Contents/Resources/app/node_modules"; put "$S/Foo.app/Contents/Resources/app/package.json" '{}'
put "$S/Foo.app/Contents/Info.plist" '<plist/>'
mk "$S/notapp.app/node_modules"; put "$S/notapp.app/package.json" '{}'   # no Contents/Info.plist: a project
mk "$T/prefix/lib/node_modules/tool/node_modules"; put "$T/prefix/lib/node_modules/tool/package.json" '{}'

for os in linux mac; do
  # Offered (in two scans: a scan lists the top 30).
  set -- js/node_modules deno/node_modules pnpmroot/node_modules rs/target mvn/target scala/target \
    tagged/target nx/.next tb/.turbo pc/.parcel-cache py/.pytest_cache py/.venv py/pkg/__pycache__ \
    gr/.gradle fl/.dart_tool rn/ios/Pods docs2/target/app/node_modules notapp.app/node_modules \
    deno2/node_modules nx2/.next nx-js/.next nx-cjs/.next nx-ts/.next tb2/.turbo py/.mypy_cache py/.ruff_cache \
    py/mac/__pycache__ gr-settings.gradle/.gradle gr-build.gradle/.gradle gr-build.gradle.kts/.gradle \
    gr-gradlew/.gradle rn2/ios/Pods
  half=$(($# / 2)); k=0
  for part in "${*:1:half}" "${*:half+1}"; do
    roots=(); for d in $part; do roots+=(-p "$S/${d%%/*}"); done
    r=$(OS=$os recs "${roots[@]}")
    [ "$(printf '%s\n' "$r" | grep -c .)" -lt 30 ] || { echo "FAIL: $os: 30 rows: the top 30 may hide one"; fail=1; }
    for d in $part; do
      CASE="$os: offered: $d"; check eval 'printf "%s\n" "$r" | grep -qxF -- "$S/$d"'
    done
  done
  # Not offered: a scan of only these and of js and docs2 (which show what must not be offered
  # with them), so the top 30 cannot hide one.
  NEG="docs loose novenv mixed deep untagged badtag linktag bak pkgdir Foo.app hidden pyclink pycdir
    jst pyproj setup tbn podjs nopc np docs3"
  roots=(-p "$S/js" -p "$S/docs2"); for d in $NEG; do roots+=(-p "$S/$d"); done
  r=$(OS=$os recs "${roots[@]}")
  CASE="$os: the scan of the dirs not offered"; check eval '[ "$(printf "%s\n" "$r" | grep -c .)" -eq 2 ]'
  for d in $NEG; do
    CASE="$os: not offered: anything in $d"; check eval '! printf "%s\n" "$r" | grep -qF -- "$S/$d/"'
  done
  CASE="$os: not offered: docs2/target itself"; check eval '! printf "%s\n" "$r" | grep -qxF -- "$S/docs2/target"'
  CASE="$os: not offered: a package's node_modules inside an offered one"
  check eval '! printf "%s\n" "$r" | grep -qF -- "$S/js/node_modules/"'
  # A root that is a build output itself, also through a symlink: judged by its physical parent.
  ln -sfn "$S/js/node_modules" "$T/nm"
  for root in "$S/js/node_modules" "$T/nm"; do
    CASE="$os: -p $root (a build output)"
    check eval 'OS=$os recs -p "$root" | grep -q "node_modules$"'
  done
  CASE="$os: -p docs2/target: it is not offered, its app/node_modules is"
  r=$(OS=$os recs -p "$S/docs2/target")
  check eval '[ "$r" = "$S/docs2/target/app/node_modules" ]'
  # Roots inside an app bundle or an npm prefix, also through a symlink (no .app or lib/node_modules
  # in the spelling). The other root shows the scan ran.
  ln -sfn "$S/Foo.app/Contents/Resources" "$T/res"; ln -sfn "$T/prefix/lib/node_modules/tool" "$T/tool"
  for root in "$S/Foo.app/Contents/Resources" "$T/prefix/lib/node_modules/tool" "$T/res" "$T/tool"; do
    CASE="$os: a root inside an app bundle or an npm prefix: $root"
    r=$(OS=$os recs -p "$root" -p "$S/js")
    check eval '[ "$r" = "$S/js/node_modules" ]'
  done
done

# macOS ignores case: an app bundle or npm prefix spelled with capitals is one too.
CASE="mac: Bar.APP and Lib/node_modules"
U=$T/up; mk "$U/Bar.APP/Contents/Resources/app/node_modules"; put "$U/Bar.APP/Contents/Resources/app/package.json" '{}'
put "$U/Bar.APP/Contents/Info.plist" '<plist/>'
mk "$U/pfx/Lib/node_modules/tool/node_modules"; put "$U/pfx/Lib/node_modules/tool/package.json" '{}'
mk "$U/ok/node_modules"; put "$U/ok/package.json" '{}'
r=$(OS=mac recs -p "$U")
check eval '[ "$r" = "$U/ok/node_modules" ]'
# A root named target that is a symlink to one that fails is searched like the target itself.
CASE="a root ~/lnk/target that is a symlink to a docs target"
mkdir -p "$T/lnk"; ln -sfn "$S/docs2/target" "$T/lnk/target"
r=$(recs -p "$T/lnk/target")
check eval '[ "$r" = "$S/docs2/target/app/node_modules" ]'   # a dir under ~ is recorded by its physical path

# The report shows the same rows, and deleting from the checklist deletes the offered dir only.
CASE="the checklist deletes the docs2/target/app/node_modules it offers, not docs2/target"
rm -rf "$S"; mk "$S/docs2/target/app/node_modules"; put "$S/docs2/target/app/package.json" '{}'; put "$S/docs2/target/index.md"
out=$(printf 'y\n yy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=linux NO_COLOR=1 TERM=xterm PATH=$ND:/usr/bin:/bin \
  "$CB" -q -m 1 -p "$S" 2>&1))
check eval 'printf "%s\n" "$out" | grep -q "~/src/docs2/target/app/node_modules"'
check eval '[ ! -e "$S/docs2/target/app/node_modules" ] && [ -e "$S/docs2/target/app/package.json" ] && [ -e "$S/docs2/target/index.md" ]'

[ $fail -eq 0 ] && echo PASS
exit $fail
