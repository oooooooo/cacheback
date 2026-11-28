# shellcheck shell=bash disable=SC2034  # ND is for the tests that source this file.
# Sourced first by every test: the test sees only its sandbox, never the developer's machine.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/nodocker   # a docker that always fails, on every PATH
# The developer's tool variables move tool dirs (cacheback hides those), and the others change
# what cacheback scans or how it runs: none of them reaches a test.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  PYENV_VERSION RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH ANDROID_HOME ANDROID_SDK_ROOT \
  XDG_CACHE_HOME CB_ASSUME_TTY BASH_ENV
