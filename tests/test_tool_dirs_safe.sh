#!/usr/bin/env bash
# shellcheck disable=SC2088,SC2016  # "~/..." is literal cacheback output; stubs hold literal $ variables.
# Tests that miss a docker stub must not reach the real engine (select-all would remove images).
unset DOCKER_CONTEXT; export DOCKER_HOST=unix:///nonexistent/cacheback-tests.sock DOCKER_CONFIG=/nonexistent/cacheback-tests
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
mk "$T/.gradle/wrapper/dists/gradle-7.0"; mk "$T/.nvm/versions/node/v18.0.0/lib/node_modules/npm"
mk "$T/Library/Android/sdk/x/node_modules"; mk "$T/Android/Sdk/x/node_modules"
mk "$T/src/app/node_modules"; mk "$T/src/app/.gradle"; mk "$T/.work/app/node_modules"
cb() { (cd "$T" && HOME=$T CB_OS=mac NO_COLOR=1 PATH=/usr/bin:/bin "$CB" "$@" 2>/dev/null); }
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
# A hidden dir named with -p is scanned as asked.
cb -t -p "$T/.work" | awk -F'\t' '$2=="project"{print $4}' | grep -qx "$T/.work/app/node_modules" ||
  { echo "FAIL: project under an explicitly named hidden dir not offered"; fail=1; }

# XDG_CACHE_HOME with a space: the printed Homebrew command removes exactly that dir.
X="$T/cache dir"; mk "$X/Homebrew"; head -c 1100000 /dev/urandom > "$X/Homebrew/b"
out=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux NO_COLOR=1 PATH=/usr/bin:/bin "$CB" -q -m 1 2>&1)
line=$(printf '%s\n' "$out" | grep -F 'Homebrew' | grep -F -- '-> rm -rf ' | head -1)
args=${line#*-> rm -rf }
[ -n "$line" ] || { echo "FAIL: no rm line for the Homebrew cache"; fail=1; }
got=$(cd "$T" && HOME=$T bash --norc -c "printf '%s\n' $args" 2>&1)
[ "$got" = "$X/Homebrew" ] || { echo "FAIL: printed command reads as '$got'"; fail=1; }
tsv=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux PATH=/usr/bin:/bin "$CB" -t -m 1)
printf '%s\n' "$tsv" | awk -F'\t' -v t="$X/Homebrew" '$3=="rm" && $4==t' | grep -q . || { echo "FAIL: no rm record for the Homebrew cache"; fail=1; }
# A home dir whose name has glob characters is matched literally.
G="$T/h[1]*"; mk "$G/.gradle/wrapper/dists/gradle-7.0"; mk "$G/src/app/node_modules"
targets=$(cd "$G" && HOME=$G CB_OS=linux PATH=/usr/bin:/bin "$CB" -t -p "$G" 2>/dev/null | awk -F'\t' '$2=="project"{print $4}')
printf '%s\n' "$targets" | grep -qxF -- "$G/src/app/node_modules" || { echo "FAIL: glob home: project not offered"; fail=1; }
printf '%s\n' "$targets" | grep -qxF -- "$G/.gradle" && { echo "FAIL: glob home: ~/.gradle offered"; fail=1; }
rm -rf "$G"

# A note after a printed cache command is never read as more paths to delete.
mk "$X/ms-playwright"; head -c 1100000 /dev/urandom > "$X/ms-playwright/b"
out=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux NO_COLOR=1 PATH=/usr/bin:/bin "$CB" -q -m 1 2>&1)
line=$(printf '%s\n' "$out" | grep -F -- '-> rm -rf ' | grep -F 'ms-playwright' | head -1)
got=$(cd "$T" && HOME=$T bash --norc -c "rm() { printf '%s\n' \"\$@\"; }; ${line#*-> }" 2>/dev/null)
[ -n "$line" ] || { echo "FAIL: no rm line for ms-playwright"; fail=1; }
# Pasted whole, the note "(if unused)" is a syntax error: nothing runs, which is fine too.
[ -z "$got" ] || [ "$got" = "$(printf '%s\n' -rf "$X/ms-playwright")" ] || { echo "FAIL: playwright command removes: $got"; fail=1; }

# The checklist deletes exactly the Homebrew cache under the spaced dir; a rescan no longer finds it.
mkdir -p "$T/cache"; touch "$T/cache/keep" "$T/dir"
out=$(printf 'y\nayy\n' | (cd "$T" && CB_ASSUME_TTY=1 HOME=$T XDG_CACHE_HOME=$X CB_OS=linux NO_COLOR=1 TERM=xterm PATH=/usr/bin:/bin "$CB" -q -m 1 2>&1))
[ ! -e "$X/Homebrew" ] || { echo "FAIL: checklist left the Homebrew cache"; fail=1; }
[ -e "$T/cache/keep" ] && [ -e "$T/dir" ] && [ -d "$X" ] || { echo "FAIL: checklist removed a neighbour of the spaced path"; fail=1; }
tsv=$(cd "$T" && HOME=$T XDG_CACHE_HOME=$X CB_OS=linux PATH=/usr/bin:/bin "$CB" -t -m 1)
printf '%s\n' "$tsv" | grep -qF "$X/Homebrew" && { echo "FAIL: rescan still offers the Homebrew cache"; fail=1; }

[ $fail -eq 0 ] && echo PASS
exit $fail
