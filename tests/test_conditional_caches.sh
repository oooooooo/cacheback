#!/usr/bin/env bash
# shellcheck disable=SC2088  # "~/..." is the literal text cacheback prints, not a path to expand.
. "$(dirname "$0")/lib/env.sh" || exit 1
# Caches that are safe to delete only after a check the script cannot make are never offered:
# Playwright and Puppeteer browsers are pinned per tool version (one a project still uses would
# go), and ~/.m2/repository holds what `mvn install` put there, which is not re-downloaded.
# Their rows show a hint with no command to paste.
CB=${1:-$(cd "$(dirname "$0")/.." && pwd)/cacheback}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mk() { mkdir -p "$1"; head -c 2000000 /dev/zero > "$1/a"; }
fail=0
for os in linux mac; do
  H="$T/$os"; mk "$H/.m2/repository"; mk "$H/.cache/Homebrew"
  if [ $os = mac ]; then mk "$H/Library/Caches/ms-playwright"; mk "$H/Library/Caches/Homebrew"; mk "$H/.cache/puppeteer"
  else mk "$H/.cache/ms-playwright"; mk "$H/.cache/puppeteer"; fi
  recs=$(HOME=$H CB_OS=$os PATH=$ND:/usr/bin:/bin "$CB" -t -m 1 2>&1)
  for d in ms-playwright puppeteer .m2/repository; do
    printf '%s\n' "$recs" | cut -f4 | grep -qF -- "$d" && { echo "FAIL: $os: $d offered: $(printf '%s\n' "$recs" | grep -F -- "$d")"; fail=1; }
  done
  # A plain rm hint is still offered (the change is not "offer nothing").
  printf '%s\n' "$recs" | cut -f3 | grep -qx delete || { echo "FAIL: $os: no delete record left"; fail=1; }
  out=$(HOME=$H CB_OS=$os NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -q -m 1 2>&1)
  for d in ms-playwright puppeteer .m2/repository; do
    line=$(printf '%s\n' "$out" | grep -F -- "/$d " | head -1)
    [ -n "$line" ] || { echo "FAIL: $os: no row for $d"; fail=1; continue; }
    case $line in *"rm -rf"*) echo "FAIL: $os: $d row prints rm: $line"; fail=1 ;; esac
  done
done
# workspaceStorage holds each workspace's editor and extension state (ExtensionContext.storageUri):
# not a cache, so its row says so and suggests no cleanup.
H="$T/vscode"; mk "$H/Library/Application Support/Code/User/workspaceStorage/0123abcd"
out=$(HOME=$H CB_OS=mac NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -q -n -m 1 2>&1)
line=$(printf '%s\n' "$out" | grep -F 'workspaceStorage' | head -1)
case $line in
  *"per-workspace state of the editor and extensions, not a cache"*) ;;
  *) echo "FAIL: workspaceStorage row: $line"; fail=1 ;;
esac
case $line in *delete*|*"rm -rf"*) echo "FAIL: workspaceStorage row suggests deleting: $line"; fail=1 ;; esac
# Trash holds files the user deleted (maybe the only copy) and Logs the record of a crash: both
# are offered only as review. Docker prune commands remove stopped containers, unused images and
# volumes, and buildx prune acts on whichever builder is current: shown as hints, never run.
for os in linux mac; do
  H="$T/r$os"; mk "$H/.docker/buildx"; mk "$H/.local/share/docker"; mk "$H/Library/Containers/com.docker.docker"
  if [ $os = mac ]; then mk "$H/Library/Logs/App"; d="$H/Library/Logs"; else mk "$H/.local/share/Trash/files"; d="$H/.local/share/Trash"; fi
  recs=$(HOME=$H CB_OS=$os PATH=$ND:/usr/bin:/bin "$CB" -t -m 1 2>&1)
  printf '%s\n' "$recs" | cut -f2-4 | grep -qxF "review	empty	$d" || { echo "FAIL: $os: ${d##*/} not offered as review: $recs"; fail=1; }
  printf '%s\n' "$recs" | grep -q 'docker' && { echo "FAIL: $os: a docker command is offered: $recs"; fail=1; }
  out=$(HOME=$H CB_OS=$os NO_COLOR=1 PATH=$ND:/usr/bin:/bin "$CB" -n -q -m 1 2>&1)
  printf '%s\n' "$out" | grep -E 'prune' | grep -E -- '-> docker (system|buildx) prune' && { echo "FAIL: $os: a prune command is printed"; fail=1; }
done
[ $fail -eq 0 ] && echo "PASS: conditional caches are shown but never offered"
exit $fail
