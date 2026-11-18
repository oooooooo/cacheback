#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016  # "~/..." is the literal text cacheback prints, not a path to expand.
# A version name starting with "-" reaches the tool after "--" where the tool supports it
# (fnm, rustup, asdf), so it is not read as an option. pyenv rejects such names outright,
# so no command is shown or emitted for them. Plain names get no "--". A "-" name never
# counts as the newest version.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
# Tool locations come from these when set; tests must only see the sandbox HOME.
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/.local/share/fnm/node-versions/-x" "$T/.local/share/fnm/node-versions/-a b" "$T/.local/share/fnm/node-versions/v19.0.0" \
  "$T/.local/share/fnm/node-versions/v20.0.0" "$T/.rustup/toolchains/-x" "$T/.rustup/toolchains/stable-a" \
  "$T/.asdf/installs/nodejs/-x" "$T/.asdf/installs/nodejs/9.0" \
  "$T/.pyenv/versions/-x" "$T/.pyenv/versions/3.12.0"
printf '#!/bin/sh\n[ "$1" = default ] && echo "stable-a (default)"\n' > "$T/bin/rustup"
chmod +x "$T/bin/rustup"
fail=0
tsv=$(cd "$T" && HOME=$T CB_OS=linux PATH=$T/bin:/usr/bin:/bin "$CB" -t)
cmds=$(printf '%s\n' "$tsv" | awk -F'\t' '$3=="cmd"{print $4}')
for want in "fnm uninstall -- -x" "fnm uninstall -- '-a b'" "fnm uninstall v19.0.0" "rustup toolchain uninstall -- -x" \
            "asdf uninstall nodejs -- -x"; do
  printf '%s\n' "$cmds" | grep -Fxq -- "$want" || { echo "FAIL: -t lacks: $want"; fail=1; }
done
printf '%s\n' "$tsv" | grep -F -- '.pyenv/versions/-x' && { echo "FAIL: pyenv -x emitted"; fail=1; }
out=$(cd "$T" && HOME=$T CB_OS=linux NO_COLOR=1 PATH=$T/bin:/usr/bin:/bin "$CB" -q 2>&1)
printf '%s\n' "$out" | grep -F -- '~/.pyenv/versions/-x' | grep -q -- '->' && { echo "FAIL: pyenv -x shows a command"; fail=1; }
printf '%s\n' "$out" | grep -Fq -- '-> fnm uninstall -- -x' || { echo "FAIL: report lacks fnm -- hint"; fail=1; }
# sort -V ranks "-x" above real versions; the newest real version must still be kept.
printf '%s\n' "$tsv" | grep -F -- '.pyenv/versions/3.12.0' && { echo "FAIL: newest pyenv 3.12.0 offered"; fail=1; }
printf '%s\n' "$cmds" | grep -Fxq 'fnm uninstall v20.0.0' && { echo "FAIL: newest fnm v20.0.0 offered"; fail=1; }
[ $fail -eq 0 ] && echo PASS
exit $fail
