#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Project rows use the same columns as Known caches; "->" is followed by a runnable command only.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/.npm/_cacache" "$T/src/app/node_modules"
head -c 2000000 /dev/zero > "$T/.npm/_cacache/a"; head -c 10000 /dev/zero > "$T/src/app/node_modules/x"; echo "{}" > "$T/src/app/package.json"
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 -p "$T/src" 2>&1)
fail=0
cols() { printf '%s\n' "$out" | grep -F -- "$1" | head -1 | awk -v p="$1" '{ print index($0, p) "," index($0, "->") }'; }
k=$(cols '~/.npm/_cacache ')
p=$(cols '~/src/app/node_modules, modified ')
[ -n "$k" ] && [ "$p" = "$k" ] || { echo "FAIL: columns of the project row = $p, known = $k"; fail=1; }
printf '%s\n' "$out" | grep -Eq '~/src/app/node_modules, modified [0-9-]+ +-> rm -rf ~/src/app/node_modules  \(.*install\)$' || { echo "FAIL: project row"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
