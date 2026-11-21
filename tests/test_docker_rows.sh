#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016  # "~/..." is the literal text cacheback prints, not a path to expand.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Docker types are rows like Known caches: reclaimable size, type, then a command that removes
# nothing that may hold data (no blanket prune of images, containers or volumes).
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/.npm/_cacache"; head -c 2000000 /dev/zero > "$T/.npm/_cacache/a"
cat > "$T/bin/docker" <<'D'
#!/bin/sh
[ "$1" = info ] && exit 0
if [ "$1 $2" = "system df" ]; then
  printf '%s\n' 'Images|13|1|8.786GB|6.311GB (71%)' 'Containers|1|0|184.3kB|184.3kB (100%)' \
    'Local Volumes|7|4|2.532GB|1.761GB (69%)' 'Build Cache|224|0|1.2PB|1.1PB'
fi
D
chmod +x "$T/bin/docker"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1)
fail=0
cols() { printf '%s\n' "$out" | grep -F -- "$1" | head -1 | awk -v p="$1" '{ print index($0, p) "," index($0, "->") }'; }
k=$(cols '~/.npm/_cacache ')
t='Local Volumes: '
[ "$(cols "$t")" = "$k" ] || { echo "FAIL: columns of '$t' = $(cols "$t"), known = $k"; fail=1; }
chk() { printf '%s\n' "$out" | grep -Eq -- "$1" || { echo "FAIL: no row: $1"; fail=1; }; }
chk '^ +5\.9G  Images: 13 total, 1 active \(8\.786GB used\)  \(unused ones are listed below\)$'
chk '^ +180K  Containers: 1 total, 0 active \(184\.3kB used\)  \(stopped ones are listed below\)$'
chk '^ +1\.6G  Local Volumes: 7 total, 4 active .*-> docker volume ls -f dangling=true  \(may hold databases; docker volume rm NAME\)$'
# PB must not be read as bytes (which would print 0K).
chk '^ *[0-9]{7}\.[0-9]G  Build Cache: 224 total, 0 active .*-> docker builder prune$'
printf '%s\n' "$out" | grep -q 'RECLAIMABLE' && { echo "FAIL: raw docker table still printed"; fail=1; }
# A CLI whose --format lacks these fields (e.g. Podman's shim) still gets the plain table.
printf '#!/bin/sh\n[ "$1" = info ] && exit 0\n[ "$3" = --format ] && exit 125\necho "TYPE TOTAL RECLAIMABLE"\n' > "$T/bin/docker"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1)
printf '%s\n' "$out" | grep -q '^  TYPE TOTAL RECLAIMABLE$' || { echo "FAIL: no fallback table"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
