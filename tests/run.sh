#!/usr/bin/env bash
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
# Runs every tests/test_*.sh against ../cacheback (or the script given as $1).
# Tool locations come from these when set; tests must only see the sandbox HOME.
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME
cd "$(dirname "$0")" || exit 1
fail=0
for t in ./test_*.sh; do
  if out=$("$t" "$@" 2>&1); then echo "ok   $t"; else echo "FAIL $t"; printf '%s\n' "$out" | sed 's/^/     /'; fail=1; fi
done
exit $fail
