#!/usr/bin/env bash
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Project scan never offers a path other than the build output it found: names with a newline
# are skipped, and a trailing space is kept.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/src/a" "$T/src/a
b/node_modules" "$T/src/c /node_modules"
head -c 300000 /dev/zero > "$T/src/a
b/node_modules/x"
head -c 300000 /dev/zero > "$T/src/c /node_modules/x"
echo '{}' > "$T/src/a
b/package.json"; echo '{}' > "$T/src/c /package.json"
fail=0
err=$(cd "$T" && HOME=$T CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -p "$T/src" 2>&1 >/dev/null)
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=$ND:/usr/bin:/bin "$CB" -t -p "$T/src" 2>/dev/null | awk -F'\t' '$2=="project"')
[ -z "$err" ] || { echo "FAIL: stderr: $err"; fail=1; }
printf '%s\n' "$tsv" | awk -F'\t' -v t="$T/src/a" '$4==t' | grep -q . && { echo "FAIL: unrelated ~/src/a offered"; fail=1; }
printf '%s\n' "$tsv" | awk -F'\t' '$1 !~ /^[0-9]+$/ || $4==""' | grep -q . && { echo "FAIL: malformed record"; fail=1; }
printf '%s\n' "$tsv" | awk -F'\t' -v t="$T/src/c /node_modules" '$4==t' | grep -q . || { echo "FAIL: trailing-space dir not offered exactly"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
