#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016,SC2034,SC2329  # "~/..." is literal output; stubs hold literal $; checks read variables and helpers inside eval.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
ND=$(cd "$(dirname "$0")" && pwd)/nodocker   # a docker that always fails, on every PATH below
# The developer's tool variables move tool dirs (cacheback hides those): not into the tests.
unset NVM_DIR FNM_DIR VOLTA_HOME PNPM_HOME BUN_INSTALL DENO_DIR CARGO_HOME RUSTUP_HOME PYENV_ROOT \
  RBENV_ROOT ASDF_DATA_DIR SDKMAN_DIR GRADLE_USER_HOME GOMODCACHE PIPX_HOME POETRY_HOME \
  MAMBA_ROOT_PREFIX NPM_CONFIG_PREFIX npm_config_prefix N_PREFIX GOPATH
# Installed tool versions are never offered: no "Old versions" section, no record that deletes
# a version dir or one of its parents, no command that prunes versions, and selecting
# everything in the delete checklist leaves every version in place. Version managers are never
# run. Their parent dirs still show their size under Known caches, with a hint of what to do.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
unset RUSTUP_HOME PYENV_ROOT PYENV_VERSION RBENV_ROOT FNM_DIR ASDF_DATA_DIR SDKMAN_DIR \
  GRADLE_USER_HOME ANDROID_HOME ANDROID_SDK_ROOT XDG_CACHE_HOME CB_ASSUME_TTY
fail=0
setup() { # os
  T=$(mktemp -d)
  V=()
  add() { mkdir -p "$T/$1"; head -c 1100000 /dev/zero > "$T/$1/a"; V+=("$T/$1"); }
  addf() { mkdir -p "$(dirname "$T/$1")"; head -c 1100000 /dev/zero > "$T/$1"; V+=("$T/$1"); }
  addf .local/share/claude/versions/1.0.0; addf .local/share/claude/versions/2.0.0
  mkdir -p "$T/.local/bin"; ln -s "$T/.local/share/claude/versions/2.0.0" "$T/.local/bin/claude"
  add .local/share/cursor-agent/versions/1.0.0; add .local/share/cursor-agent/versions/2.0.0
  add .local/share/mise/installs/node/18.0.0; add .local/share/mise/installs/node/20.0.0
  add .nvm/versions/node/v18.0.0; add .nvm/versions/node/v20.0.0
  add .local/share/fnm/node-versions/v18.0.0; add .local/share/fnm/node-versions/v20.0.0
  add .pyenv/versions/3.11.0; add .pyenv/versions/3.12.0
  add .rbenv/versions/3.2.0; add .rbenv/versions/3.3.0
  add .rustup/toolchains/1.70-x; add .rustup/toolchains/stable-x
  add .asdf/installs/nodejs/18.0.0; add .asdf/installs/nodejs/20.0.0
  add .sdkman/candidates/java/17.0; add .sdkman/candidates/java/21.0
  add .local/share/uv/python/cpython-3.11.0-linux; add .local/share/uv/python/cpython-3.12.0-linux
  add .gradle/wrapper/dists/gradle-7.0; add .gradle/wrapper/dists/gradle-8.0
  add .vscode-server/bin/aaa; add .vscode-server/bin/bbb
  add .vscode-server/cli/servers/Stable-aaa; add .vscode-server/cli/servers/Stable-bbb
  add .vscode-server-insiders/bin/aaa; add .vscode-server-insiders/bin/bbb
  add .vscode-server/extensions/pub.ext-1.0.0; add .vscode-server/extensions/pub.ext-1.0.1
  add .cursor-server/bin/aaa; add .cursor-server/bin/bbb
  add .vscode/extensions/pub.ext-1.0.0; add .vscode/extensions/pub.ext-1.0.1
  add .cursor/extensions/pub.ext-1.0.0; add .cursor/extensions/pub.ext-1.0.1
  add .gem/ruby/3.2.0/gems/foo-1.0; add .gem/ruby/3.2.0/gems/foo-2.0
  add .vagrant.d/boxes/base/1.0; add .vagrant.d/boxes/base/2.0
  if [ "$1" = mac ]; then
    add "Library/Application Support/fnm/node-versions/v18.0.0"; add "Library/Application Support/fnm/node-versions/v20.0.0"
    for c in build-tools/33.0.0 build-tools/34.0.0 platforms/android-33 platforms/android-34 ndk/25.0 ndk/26.0 cmake/3.18 cmake/3.22; do
      add "Library/Android/sdk/$c"
    done
    add Library/Caches/JetBrains/IntelliJIdea2023.1; add Library/Caches/JetBrains/IntelliJIdea2024.1
    add "Library/Application Support/JetBrains/IntelliJIdea2023.1"
    add "Library/Application Support/JetBrains/IntelliJIdea2024.1"
    add "Library/Developer/Xcode/iOS DeviceSupport/16.0"; add "Library/Developer/Xcode/iOS DeviceSupport/17.0"
    add "Library/Developer/Xcode/watchOS DeviceSupport/9.0"; add "Library/Developer/Xcode/watchOS DeviceSupport/10.0"
    add Library/Developer/CoreSimulator/Devices/AAAA; add Library/Developer/CoreSimulator/Devices/BBBB
    HB=Library/Caches/Homebrew
  else
    for c in build-tools/33.0.0 build-tools/34.0.0 platforms/android-33 platforms/android-34 ndk/25.0 ndk/26.0 cmake/3.18 cmake/3.22; do
      add "Android/Sdk/$c"
    done
    add .cache/JetBrains/IntelliJIdea2023.1; add .cache/JetBrains/IntelliJIdea2024.1
    add .config/JetBrains/IntelliJIdea2023.1; add .config/JetBrains/IntelliJIdea2024.1
    add .local/share/JetBrains/IntelliJIdea2023.1; add .local/share/JetBrains/IntelliJIdea2024.1
    HB=.cache/Homebrew
  fi
  # Caches that are still offered, so the checklist opens and a retained command runs.
  # The Homebrew download cache is removed as a folder, not with brew cleanup (old kegs).
  mkdir -p "$T/.npm/_logs" "$T/.cache/uv" "$T/$HB/downloads"
  head -c 1100000 /dev/zero > "$T/.npm/_logs/a"; head -c 1100000 /dev/zero > "$T/.cache/uv/a"
  head -c 1100000 /dev/zero > "$T/$HB/downloads/a"
  mkdir -p "$T/bin"
  # Every tool that manages versions logs any call. Only "uv cache clean" may run (a retained cache).
  for tool in brew mise snap apt-get fnm rustup asdf sdk sdkmanager uv nvm pyenv rbenv gem vagrant xcrun xcode-select; do
    printf '#!/bin/sh\necho "%s $*" >> "$HOME/tool-calls"\n' "$tool" > "$T/bin/$tool"
    chmod +x "$T/bin/$tool"
  done
  # Docker's prune rows are a separate section; keep the host's Docker out of this test.
  printf '#!/bin/sh\nexit 1\n' > "$T/bin/docker"; chmod +x "$T/bin/docker"
  # Answer dry runs the way the real tools do, in case the script asks anyway.
  cat > "$T/bin/brew" <<'B'
#!/bin/sh
echo "brew $*" >> "$HOME/tool-calls"
case "$1 $2" in
  "cleanup -n") echo "Would remove: /x/a" ;;
  "autoremove -n") echo "==> Would autoremove 3 unneeded formulae:" ;;
esac
B
  printf '#!/bin/sh\necho "mise $*" >> "$HOME/tool-calls"\necho "node@18.0.0"\n' > "$T/bin/mise"
  printf '#!/bin/sh\necho "xcrun $*" >> "$HOME/tool-calls"\necho "    iPhone 8 (AAAA) (Shutdown) (unavailable, runtime missing)"\n' > "$T/bin/xcrun"
  printf '#!/bin/sh\necho "snap $*" >> "$HOME/tool-calls"\necho "foo  1.0  1  latest  x  disabled"\n' > "$T/bin/snap"
  printf '#!/bin/sh\necho "apt-get $*" >> "$HOME/tool-calls"\necho "Remv foo [1.0]"\n' > "$T/bin/apt-get"
}
cleanup() { rm -rf "$T"; }
check() { "$@" || { echo "FAIL: $CASE: $*"; fail=1; }; }
cb() { (cd "$T" && HOME=$T CB_OS=$OSB NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" "$@" 2>&1); }
all_there() { # every version still holds its payload (a dir's sentinel file, or the file itself)
  local v f; for v in "${V[@]}"; do
    f=$v; [ -d "$v" ] && f=$v/a
    [ -f "$f" ] && [ "$(wc -c < "$f")" -eq 1100000 ] || { echo "gone: $f"; return 1; }
  done
}
only_uv_called() { [ ! -e "$T/tool-calls" ] || ! grep -vx 'uv cache clean' "$T/tool-calls"; }
# A record deletes a protected path when its target is that path or one of its parents.
offers_version() { # tsv
  local lv kd tg v
  while IFS=$'\t' read -r _ lv kd tg _; do
    [ "$lv" = old ] && { echo "old record: $tg"; return 0; }
    case $kd in
      delete|empty) for v in "${V[@]}"; do case $v/ in "$tg"/*) echo "deletes $v via $tg"; return 0 ;; esac; done ;;
      run) case $tg in *uninstall*|*prune*|*cleanup*|*autoremove*|*simctl*|*sdkmanager*|*"snap remove"*)
             echo "prunes: $tg"; return 0 ;; esac ;;
      # An action this check does not know could delete anything: count it as offered.
      *) echo "unknown action $kd: $tg"; return 0 ;;
    esac
  done <<< "$1"
  return 1
}

for OSB in linux mac; do
  CASE="$OSB report"; setup "$OSB"
  out=$(cb -q -m 1); st=$?
  check [ "$st" -eq 0 ]
  check eval '! printf "%s\n" "$out" | grep -q "Old versions"'
  check eval '! printf "%s\n" "$out" | grep -Fq "[old]"'
  # A printed command of a version manager; hints with a <placeholder> only describe what to do.
  check eval '! printf "%s\n" "$out" | grep -F -- "->" | grep -v "<" |
    grep -Eq -- "-> (sudo )?(brew|mise|gem|vagrant|xcrun|sdkmanager|fnm|rustup|asdf|nvm|pyenv|rbenv|sdk|uv python|snap|apt autoremove)( |$)"'
  for v in "${V[@]}"; do sv="~/${v#"$T"/}"; check eval '! printf "%s\n" "$out" | grep -Fq -- "$sv"'; done
  # The parent dirs of the versions keep a Known caches row with a hint of what to do.
  check eval '! printf "%s\n" "$out" | grep -Fq "see \"Old versions\" below"'
  rows=".nvm/versions .pyenv/versions .rbenv/versions .sdkman/candidates .rustup/toolchains .local/share/mise
        .local/share/claude/versions .local/share/cursor-agent/versions .gradle/wrapper/dists .gem .vagrant.d/boxes"
  if [ "$OSB" = mac ]; then rows+=" Library/Android/sdk Library/Caches/JetBrains Library/Developer/CoreSimulator/Devices"
  else rows+=" Android/Sdk .cache/JetBrains .vscode-server .cursor-server"; fi
  for p in $rows; do
    check eval 'printf "%s\n" "$out" | grep -Eq -- "^ +[0-9.]+[KMG]  ~/${p//./\\.} +-> [^ ]"'
  done
  check all_there
  check eval '[ ! -e "$T/tool-calls" ]'
  cleanup

  CASE="$OSB -t"; setup "$OSB"
  tsv=$(cb -t -m 1); st=$?
  check [ "$st" -eq 0 ]
  check eval '! printf "%s\n" "$tsv" | awk -F"\t" "NF!=5" | grep -q .'
  check eval 'printf "%s\n" "$tsv" | awk -F"\t" -v t="$T/.npm/_logs" "\$4==t" | grep -q .'
  check eval '! offers_version "$tsv"'
  check eval '! printf "%s\n" "$tsv" | cut -f2,3 | grep -vxE "(cache|review|project)	(delete|empty|run)"'
  check all_there
  check eval '[ ! -e "$T/tool-calls" ]'
  cleanup

  CASE="$OSB select all"; setup "$OSB"
  # y to the prompt, a selects everything offered, y opens the confirmation, y confirms.
  out=$(printf 'y\nayy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T CB_OS=$OSB NO_COLOR=1 TERM=xterm PATH=$T/bin:$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1))
  check eval 'printf "%s\n" "$out" | grep -q "^Done: "'
  check eval '[ ! -e "$T/.npm/_logs" ]'
  check eval '[ ! -e "$T/$HB" ]'
  check eval 'grep -qx "uv cache clean" "$T/tool-calls"'
  check all_there
  check only_uv_called
  # A second scan still finds every version and offers none of them.
  tsv=$(cb -t -m 1)
  check eval '! offers_version "$tsv"'
  cleanup
done

[ $fail -eq 0 ] && echo PASS
exit $fail
