#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# The "Largest directories" header is printed above its entries even with more than 20 dirs.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for i in $(seq 1 25); do mkdir -p "$T/.local/share/d$i"; head -c $((i * 10000)) /dev/zero > "$T/.local/share/d$i/a"; done
out=$(HOME=$T XDG_CACHE_HOME='' CB_OS=linux NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" 2>&1)
sec=$(printf '%s\n' "$out" | grep -A1 '^=== Largest directories in ~/.local/share and ~/.config (top 20) ===$')
if printf '%s\n' "$sec" | sed -n 2p | grep -q '~/.local/share/d25$'; then echo PASS; else echo "FAIL: header missing or not above the largest entry"; exit 1; fi
